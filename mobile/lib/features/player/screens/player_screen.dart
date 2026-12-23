import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_controller.dart';
import '../../auth/providers/auth_provider.dart';
import '../../browse/providers/recents_provider.dart';
import '../../library/providers/library_provider.dart';
import '../play_queue.dart';
import '../playback_policy.dart';
import '../widgets/player_controls.dart';
import '../widgets/player_sheets.dart';

const _seekStep = Duration(seconds: 10);

class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key, required this.queue});

  final PlayQueue queue;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen>
    with WidgetsBindingObserver {
  late final Player _player;
  late final VideoController _controller;
  late final ResumeNotifier _resume;
  late int _index;
  late PlayItem _item;

  bool _showControls = true;
  bool _isFullscreen = false;
  bool _buffering = true;
  bool _reconnecting = false;
  int _attempt = 0;
  String? _error;

  /// Paused by the viewer, not by the app going to the background.
  bool _userPaused = false;
  bool _inBackground = false;

  /// Between asking the player to open a stream and its answer.
  bool _opening = false;
  int _openCount = 0;

  /// When the current stream started moving; null while it is opening.
  DateTime? _startedAt;

  /// mpv gave up on opening the current stream.
  bool _openFailed = false;

  /// Position at the last check, for how many checks it has not moved, and for
  /// how many of those in a row the player wasn't even waiting for data.
  Duration _clock = Duration.zero;
  int _stuckChecks = 0;
  int _deadChecks = 0;

  /// Films and episodes: where to continue when the stream is (re)opened.
  Duration _position = Duration.zero;

  /// Where the stream last broke. Only getting past it earns new retries, or
  /// a file that is damaged halfway would be reopened for ever.
  Duration _failedAt = Duration.zero;

  Offset _doubleTapAt = Offset.zero;

  /// Side of the last double tap (-1 or 1) while its hint is showing.
  int? _seekHint;

  Timer? _hideTimer;
  Timer? _watchTimer;
  Timer? _retryTimer;
  Timer? _saveTimer;
  Timer? _seekHintTimer;
  final _subs = <StreamSubscription<Object>>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _resume = ref.read(resumeProvider.notifier);
    _index = widget.queue.index;
    _item = widget.queue.itemAt(_index);
    _player = Player();
    _controller = VideoController(_player);
    _tuneNetworking();
    _subs.addAll([
      _player.stream.playing.listen((_) {
        if (mounted) setState(() {});
      }),
      _player.stream.buffering.listen((buffering) {
        if (mounted) setState(() => _buffering = buffering);
      }),
      _player.stream.position.listen(_onPosition),
      _player.stream.completed.listen((done) {
        if (done) _onCompleted();
      }),
      _player.stream.error.listen((message) {
        if (_startedAt == null && isOpenFailure(message)) _openFailed = true;
      }),
    ]);
    _watchTimer = Timer.periodic(const Duration(seconds: 1), (_) => _watch());
    _saveTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_player.state.playing) _savePosition();
    });
    _openCurrent();
    _armHideTimer();
    if (ref.read(wakeLockEnabledProvider)) _setWakeLock(true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hideTimer?.cancel();
    _watchTimer?.cancel();
    _retryTimer?.cancel();
    _saveTimer?.cancel();
    _seekHintTimer?.cancel();
    for (final sub in _subs) {
      sub.cancel();
    }
    _savePosition();
    _restoreSystemUi();
    _player.dispose();
    _setWakeLock(false);
    super.dispose();
  }

  /// media_kit ships `network-timeout=5`; slow IPTV panels routinely exceed
  /// that, mpv gives up and the picture freezes. Give it room and let ffmpeg
  /// reconnect dropped HTTP connections on its own first.
  void _tuneNetworking() {
    final native = _player.platform;
    if (native is! NativePlayer) return;
    native.setProperty('network-timeout', '20');
    native.setProperty(
      'stream-lavf-o',
      'reconnect=1,reconnect_streamed=1,reconnect_on_network_error=1,'
          'reconnect_delay_max=4',
    );
    native.setProperty('demuxer-readahead-secs', '20');
  }

  // ---- Player events ----

  /// The player is supposed to be moving forward right now.
  bool get _shouldRun =>
      mounted &&
      !_opening &&
      !_userPaused &&
      !_inBackground &&
      _error == null &&
      _retryTimer?.isActive != true &&
      !_player.state.completed;

  /// Runs every second. "Playing" and "not buffering" are also reported for a
  /// stream that failed to open, so only a moving clock counts as playing.
  void _watch() {
    final position = _player.state.position;
    if (!_shouldRun || position != _clock) {
      _clock = position;
      _stuckChecks = _deadChecks = 0;
      return;
    }
    _stuckChecks++;
    // Standing still without waiting for data means the stream is gone. Don't
    // ask mpv itself: getProperty() blocks the whole app when mpv is busy.
    final waiting = _player.state.buffering && !_openFailed;
    _deadChecks = waiting ? 0 : _deadChecks + 1;
    final limit = stallTimeout(live: _item.isLive, opening: _startedAt == null);
    // Resuming a film stands still for a second or two while mpv looks for the
    // nearest key frame, so be patient unless it said that it gave up.
    final deadLimit = _openFailed ? 2 : 6;
    if (_deadChecks >= deadLimit || _stuckChecks >= limit.inSeconds) {
      _recover();
    }
  }

  void _onPosition(Duration position) {
    // Zero is also reported while a stream is opening.
    if (!mounted || _opening || position == Duration.zero) return;
    // The old stream playing out what it had buffered.
    if (_retryTimer?.isActive == true) return;
    final startedAt = _startedAt ??= DateTime.now();
    if (_reconnecting || _error != null) {
      setState(() {
        _reconnecting = false;
        _error = null;
      });
    }
    if (_item.isLive) {
      // A stream that keeps dropping after a second or two gets no new retries.
      if (DateTime.now().difference(startedAt) > _seekStep) _attempt = 0;
      return;
    }
    _position = position;
    if (_attempt > 0 && position - _failedAt > _seekStep) _attempt = 0;
  }

  void _onCompleted() {
    // A live stream never "ends": the server dropped us, and keep-open would
    // freeze on the last frame.
    if (_item.isLive || !isFinished(_position, _player.state.duration)) {
      _recover();
      return;
    }
    _resume.remove(_item.key);
    // Else leaving the screen would save the last second again.
    _position = Duration.zero;
    final next = widget.queue.step(_index, 1);
    if (next != null) {
      _switchTo(next);
    } else if (mounted) {
      _userPaused = true;
      setState(() => _showControls = true);
    }
  }

  /// Schedules an automatic reopen, or shows the error once the retry policy
  /// gives up. mpv's own messages contain the stream URL, password included,
  /// so they stay off the screen.
  void _recover() {
    if (!mounted || _retryTimer?.isActive == true) return;
    _stuckChecks = _deadChecks = 0;
    _failedAt = _position;
    final delay = reconnectDelay(_attempt, live: _item.isLive);
    if (delay == null) {
      setState(() {
        _reconnecting = false;
        _error = _item.isLive
            ? 'Yayın açılamadı. Kanal kapalı olabilir ya da bağlantın kesildi.'
            : 'Video açılamadı. Dosya sunucuda olmayabilir ya da bağlantın kesildi.';
        _showControls = true;
      });
      return;
    }
    setState(() => _reconnecting = true);
    _retryTimer = Timer(delay, () {
      _attempt++;
      _open();
    });
  }

  // ---- Opening ----

  /// Something new to play: picks up the saved position.
  void _openCurrent() {
    final item = _item;
    _position = ref.read(resumeProvider)[item.key]?.position ?? Duration.zero;
    if (item.channel case final channel?) {
      // Deferred: providers can't be modified while initState is building.
      Future.microtask(
        () => ref.read(recentsProvider.notifier).add(channel.id),
      );
    }
    _retry();
  }

  /// Opened by the viewer, so with a fresh retry budget.
  void _retry() {
    _attempt = 0;
    _failedAt = _position;
    _reconnecting = false;
    _userPaused = false;
    _open();
  }

  Future<void> _open() async {
    _retryTimer?.cancel();
    _opening = true;
    // Changing channel quickly overlaps two of these; the last one decides.
    final ticket = ++_openCount;
    _startedAt = null;
    _openFailed = false;
    _stuckChecks = _deadChecks = 0;
    setState(() {
      _error = null;
      _buffering = true;
    });
    final userAgent = ref.read(authProvider).credentials?.userAgent?.trim();
    try {
      await _player.open(
        Media(
          _item.url,
          httpHeaders: userAgent == null || userAgent.isEmpty
              ? null
              : {'User-Agent': userAgent},
          start: _position > Duration.zero ? _position : null,
        ),
      );
      if (ticket == _openCount) _opening = false;
    } catch (_) {
      if (ticket != _openCount) return;
      _opening = false;
      _recover();
    }
  }

  void _savePosition() {
    final duration = _player.state.duration;
    if (_item.isLive || duration == Duration.zero) return;
    final item = _item;
    final position = _position;
    // Deferred: also called from dispose(), where providers can't change.
    Future.microtask(
      () => _resume.save(item.key, position, duration, seriesId: item.seriesId),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
        _inBackground = true;
        _retryTimer?.cancel();
        _savePosition();
        _player.pause();
      case AppLifecycleState.resumed:
        _inBackground = false;
        if (_userPaused || _error != null) return;
        // Android drops the video surface in background; reopening a live
        // stream also jumps back to the live edge instead of stale buffer.
        if (_item.isLive) {
          _open();
        } else {
          _player.play();
        }
      default:
    }
  }

  // ---- Commands ----

  void _switchTo(int index) {
    if (index == _index || !mounted) return;
    HapticFeedback.selectionClick();
    _savePosition();
    setState(() {
      _index = index;
      _item = widget.queue.itemAt(index);
      // Flash the overlay so the new name is visible.
      _showControls = true;
    });
    _openCurrent();
    _armHideTimer();
  }

  VoidCallback? _stepper(int delta) {
    final target = widget.queue.step(_index, delta);
    return target == null ? null : () => _switchTo(target);
  }

  void _togglePlay() {
    if (_player.state.completed && !_item.isLive) {
      // At the end: play again from the start.
      _position = Duration.zero;
      _retry();
    } else {
      _userPaused = _player.state.playing;
      if (_userPaused) _savePosition();
      _player.playOrPause();
    }
    _armHideTimer();
  }

  void _seekTo(Duration target) {
    final duration = _player.state.duration;
    if (duration == Duration.zero) return;
    final position = target < Duration.zero
        ? Duration.zero
        : target > duration
        ? duration
        : target;
    _position = position;
    _player.seek(position);
    _armHideTimer();
  }

  void _seekBy(Duration delta) => _seekTo(_player.state.position + delta);

  void _onDoubleTap() {
    final width = MediaQuery.sizeOf(context).width;
    final side = _doubleTapAt.dx < width / 3
        ? -1
        : _doubleTapAt.dx > width * 2 / 3
        ? 1
        : 0;
    if (_item.isLive || side == 0) {
      _toggleFullscreen();
      return;
    }
    HapticFeedback.selectionClick();
    _seekBy(_seekStep * side);
    _seekHintTimer?.cancel();
    setState(() => _seekHint = side);
    _seekHintTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _seekHint = null);
    });
  }

  Future<void> _openSheet<T>(
    WidgetBuilder builder, [
    void Function(T value)? onPicked,
  ]) async {
    _hideTimer?.cancel();
    final picked = await showPlayerSheet<T>(context, builder);
    if (!mounted) return;
    if (picked != null) onPicked?.call(picked);
    _armHideTimer();
  }

  void _armHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _player.state.playing) {
        setState(() => _showControls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _armHideTimer();
  }

  // ---- System UI ----

  Future<void> _toggleFullscreen() async {
    final next = !_isFullscreen;
    setState(() => _isFullscreen = next);
    _armHideTimer();
    if (next) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await _restoreSystemUi();
    }
  }

  Future<void> _restoreSystemUi() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  Future<void> _setWakeLock(bool on) async {
    try {
      await WakelockPlus.toggle(enable: on);
    } catch (_) {
      // Not worth interrupting playback for.
    }
  }

  @override
  Widget build(BuildContext context) {
    final queue = widget.queue;
    final hasQueue = queue.length > 1;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        top: !_isFullscreen,
        bottom: !_isFullscreen,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggleControls,
          onDoubleTapDown: (details) => _doubleTapAt = details.globalPosition,
          onDoubleTap: _onDoubleTap,
          // Swipe up → next channel, down → previous (TV remote feel).
          onVerticalDragEnd: _item.isLive
              ? (details) {
                  final velocity = details.primaryVelocity ?? 0;
                  if (velocity.abs() < 400) return;
                  _stepper(velocity < 0 ? 1 : -1)?.call();
                }
              : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Video(
                controller: _controller,
                controls: NoVideoControls,
                fit: BoxFit.contain,
              ),
              AnimatedOpacity(
                opacity: _showControls ? 1 : 0,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                child: IgnorePointer(
                  ignoring: !_showControls,
                  child: PlayerControls(
                    title: _item.title,
                    subtitle: _item.subtitle,
                    channel: _item.channel,
                    player: _player,
                    isFullscreen: _isFullscreen,
                    queueLabel: _item.isLive ? 'Kanallar' : 'Bölümler',
                    queuePosition: hasQueue
                        ? '${_index + 1} / ${queue.length}'
                        : null,
                    onBack: () => Navigator.of(context).maybePop(),
                    onPlayPause: _togglePlay,
                    onPrevious: _stepper(-1),
                    onNext: _stepper(1),
                    onSeek: _seekTo,
                    onSeekBy: _seekBy,
                    onScrubbing: (active) =>
                        active ? _hideTimer?.cancel() : _armHideTimer(),
                    onFullscreen: _toggleFullscreen,
                    onTracks: () => _openSheet<void>(
                      (_) => TracksSheet(player: _player, live: _item.isLive),
                    ),
                    onGuide: () => _openSheet<void>(
                      (_) => GuideSheet(channel: _item.channel!),
                    ),
                    onQueue: hasQueue
                        ? () => _openSheet<int>(
                            (_) => QueueSheet(queue: queue, current: _index),
                            _switchTo,
                          )
                        : null,
                  ),
                ),
              ),
              if (_error case final error?)
                _ErrorPanel(
                  message: error,
                  onRetry: _retry,
                  nextLabel: _item.isLive ? 'Sonraki kanal' : 'Sonraki bölüm',
                  onNext: _stepper(1),
                )
              else if (_seekHint case final side?)
                // Beside the buttons, on the side that was tapped.
                IgnorePointer(
                  child: Align(
                    alignment: Alignment(side * 0.85, -0.25),
                    child: _StatusChip(label: side < 0 ? '−10 sn' : '+10 sn'),
                  ),
                )
              else if (_reconnecting || (_buffering && !_userPaused))
                IgnorePointer(
                  child: Align(
                    // Above the buttons while they are showing.
                    alignment: Alignment(0, _showControls ? -0.4 : 0),
                    child: _StatusChip(
                      busy: true,
                      label: _reconnecting ? 'Yeniden bağlanıyor…' : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({this.label, this.busy = false});

  final String? label;
  final bool busy;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        if (busy)
          const SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: Colors.white,
            ),
          ),
        if (label case final label?)
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    ),
  );
}

/// Sits in the middle of the picture so the back button stays reachable.
class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({
    required this.message,
    required this.onRetry,
    required this.nextLabel,
    required this.onNext,
  });

  final String message;
  final VoidCallback onRetry;
  final String nextLabel;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      constraints: const BoxConstraints(maxWidth: 420),
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF141418),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 14,
        children: [
          Icon(
            Icons.wifi_off_rounded,
            color: AppColors.of(context).danger,
            size: 36,
          ),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white),
          ),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Tekrar dene'),
              ),
              if (onNext != null)
                OutlinedButton.icon(
                  onPressed: onNext,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 40),
                  ),
                  icon: const Icon(Icons.skip_next_rounded),
                  label: Text(nextLabel),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
