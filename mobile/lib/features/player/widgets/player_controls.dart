import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/xtream/xtream_models.dart';
import '../../browse/providers/catalog_provider.dart';

/// Title, transport and timeline drawn over the picture.
class PlayerControls extends StatelessWidget {
  const PlayerControls({
    super.key,
    required this.title,
    required this.subtitle,
    required this.channel,
    required this.player,
    required this.isFullscreen,
    required this.queueLabel,
    required this.queuePosition,
    required this.onBack,
    required this.onPlayPause,
    required this.onPrevious,
    required this.onNext,
    required this.onSeek,
    required this.onSeekBy,
    required this.onScrubbing,
    required this.onFullscreen,
    required this.onTracks,
    required this.onGuide,
    required this.onQueue,
  });

  final String title;
  final String? subtitle;

  /// The channel on air, or null for a film or an episode.
  final ChannelStream? channel;
  final Player player;
  final bool isFullscreen;
  final String queueLabel;
  final String? queuePosition;
  final VoidCallback onBack;
  final VoidCallback onPlayPause;

  /// Null where there is nothing before or after.
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<Duration> onSeekBy;

  /// True while a finger is on the timeline.
  final ValueChanged<bool> onScrubbing;
  final VoidCallback onFullscreen;
  final VoidCallback onTracks;
  final VoidCallback onGuide;
  final VoidCallback? onQueue;

  @override
  Widget build(BuildContext context) {
    final channel = this.channel;
    final isPlaying = player.state.playing;
    final hasQueue = onPrevious != null || onNext != null;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xB8000000), Color(0x00000000), Color(0xC8000000)],
          stops: [0, 0.45, 1],
        ),
      ),
      child: Stack(
        children: [
          Align(alignment: Alignment.topCenter, child: _topBar(context)),
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 18,
              children: [
                if (hasQueue)
                  _RoundButton(
                    icon: Icons.skip_previous_rounded,
                    tooltip: channel == null ? 'Önceki bölüm' : 'Önceki kanal',
                    onTap: onPrevious,
                  ),
                if (channel == null)
                  _RoundButton(
                    icon: Icons.replay_10_rounded,
                    tooltip: '10 saniye geri',
                    onTap: () => onSeekBy(const Duration(seconds: -10)),
                  ),
                _RoundButton(
                  icon: isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  tooltip: isPlaying ? 'Duraklat' : 'Oynat',
                  primary: true,
                  onTap: onPlayPause,
                ),
                if (channel == null)
                  _RoundButton(
                    icon: Icons.forward_10_rounded,
                    tooltip: '10 saniye ileri',
                    onTap: () => onSeekBy(const Duration(seconds: 10)),
                  ),
                if (hasQueue)
                  _RoundButton(
                    icon: Icons.skip_next_rounded,
                    tooltip: channel == null
                        ? 'Sonraki bölüm'
                        : 'Sonraki kanal',
                    onTap: onNext,
                  ),
              ],
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (channel != null)
                  NowNext(channel: channel, onTap: onGuide)
                else
                  _Timeline(
                    player: player,
                    onSeek: onSeek,
                    onScrubbing: onScrubbing,
                  ),
                _bottomBar(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _topBar(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 8, 0),
    child: Row(
      children: [
        IconButton(
          tooltip: 'Geri',
          color: Colors.white,
          onPressed: onBack,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                ),
              ),
              if (subtitle case final subtitle?)
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
            ],
          ),
        ),
        if (channel != null) const _LiveBadge(),
        const SizedBox(width: 8),
        IconButton(
          tooltip: isFullscreen ? 'Tam ekrandan çık' : 'Tam ekran',
          color: Colors.white,
          onPressed: onFullscreen,
          icon: Icon(
            isFullscreen
                ? Icons.fullscreen_exit_rounded
                : Icons.fullscreen_rounded,
          ),
        ),
      ],
    ),
  );

  Widget _bottomBar() {
    final style = TextButton.styleFrom(foregroundColor: Colors.white);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              queuePosition ?? '',
              maxLines: 1,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          TextButton.icon(
            onPressed: onTracks,
            style: style,
            icon: const Icon(Icons.tune_rounded),
            label: Text(channel == null ? 'Ses, altyazı, hız' : 'Ses, altyazı'),
          ),
          if (onQueue != null)
            TextButton.icon(
              onPressed: onQueue,
              style: style,
              icon: const Icon(Icons.format_list_bulleted_rounded),
              label: Text(queueLabel),
            ),
        ],
      ),
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.of(context).danger,
      borderRadius: BorderRadius.circular(999),
    ),
    child: const Text(
      'CANLI',
      style: TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
      ),
    ),
  );
}

/// What is on the channel now and next. Empty when the panel has no guide.
class NowNext extends ConsumerWidget {
  const NowNext({super.key, required this.channel, required this.onTap});

  final ChannelStream channel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(epgProvider(channel)).value ?? const [];
    final now = DateTime.now();
    final index = entries.indexWhere((e) => e.isOnAir(now));
    if (index < 0) return const SizedBox.shrink();
    final current = entries[index];
    final next = index + 1 < entries.length ? entries[index + 1] : null;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text(
              '${formatClock(current.start)}–${formatClock(current.end)}  '
              '${current.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            LinearProgressIndicator(
              value: current.progress(now),
              minHeight: 3,
              backgroundColor: Colors.white24,
            ),
            if (next != null)
              Text(
                '${formatClock(next.start)}  ${next.title}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
          ],
        ),
      ),
    );
  }
}

/// Elapsed time, draggable bar, total time. Rebuilds on its own: the position
/// changes many times a second.
class _Timeline extends StatefulWidget {
  const _Timeline({
    required this.player,
    required this.onSeek,
    required this.onScrubbing,
  });

  final Player player;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<bool> onScrubbing;

  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline> {
  /// Where the finger is, in milliseconds; null when not dragging.
  double? _drag;

  @override
  Widget build(BuildContext context) {
    const time = TextStyle(
      color: Colors.white,
      fontSize: 13,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    return StreamBuilder<Duration>(
      stream: widget.player.stream.position,
      builder: (context, _) {
        final state = widget.player.state;
        final total = state.duration.inMilliseconds.toDouble();
        final max = total > 0 ? total : 1.0;
        final value = (_drag ?? state.position.inMilliseconds.toDouble()).clamp(
          0.0,
          max,
        );
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Text(
                formatPosition(Duration(milliseconds: value.round())),
                style: time,
              ),
              Expanded(
                child: Slider(
                  max: max,
                  value: value,
                  secondaryTrackValue: state.buffer.inMilliseconds
                      .toDouble()
                      .clamp(value, max),
                  inactiveColor: Colors.white24,
                  semanticFormatterCallback: (ms) =>
                      formatPosition(Duration(milliseconds: ms.round())),
                  onChangeStart: (_) => widget.onScrubbing(true),
                  onChanged: total > 0
                      ? (ms) => setState(() => _drag = ms)
                      : null,
                  onChangeEnd: (ms) {
                    setState(() => _drag = null);
                    widget.onSeek(Duration(milliseconds: ms.round()));
                    widget.onScrubbing(false);
                  },
                ),
              ),
              Text(formatPosition(state.duration), style: time),
            ],
          ),
        );
      },
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onTap,
    style: IconButton.styleFrom(
      fixedSize: Size.square(primary ? 64 : 46),
      iconSize: primary ? 32 : 24,
      foregroundColor: Colors.white,
      disabledForegroundColor: Colors.white30,
      backgroundColor: primary
          ? AppColors.of(context).accent
          : Colors.white.withValues(alpha: 0.12),
      disabledBackgroundColor: Colors.white.withValues(alpha: 0.06),
    ),
    icon: Icon(icon),
  );
}
