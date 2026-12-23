import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/xtream/xtream_models.dart';
import '../../browse/providers/catalog_provider.dart';
import '../../browse/widgets/channel_tile.dart';
import '../play_queue.dart';

Future<T?> showPlayerSheet<T>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: builder,
    );

/// Channels or episodes of the running queue, opened at the current one.
/// Pops with the chosen index.
class QueueSheet extends StatefulWidget {
  const QueueSheet({super.key, required this.queue, required this.current});

  final PlayQueue queue;
  final int current;

  @override
  State<QueueSheet> createState() => _QueueSheetState();
}

class _QueueSheetState extends State<QueueSheet> {
  bool _scrolled = false;

  @override
  Widget build(BuildContext context) {
    // A fixed row height lets the list open at channel 4000 straight away.
    final text = MediaQuery.textScalerOf(context);
    final rowHeight =
        math.max(48.0, text.scale(15) * 1.5 + 2 + text.scale(12) * 1.5) +
        18 +
        8;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.95,
      builder: (context, controller) {
        if (!_scrolled) {
          _scrolled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!controller.hasClients) return;
            controller.jumpTo(
              math.min(
                math.max(0, (widget.current - 1) * rowHeight),
                controller.position.maxScrollExtent,
              ),
            );
          });
        }
        return ListView.builder(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          itemExtent: rowHeight,
          itemCount: widget.queue.length,
          itemBuilder: (context, i) {
            final item = widget.queue.itemAt(i);
            final selected = i == widget.current;
            void pick() => Navigator.pop(context, i);
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: switch (item.channel) {
                final channel? => ChannelTile(
                  stream: channel,
                  selected: selected,
                  onTap: pick,
                ),
                null => ListTile(
                  selected: selected,
                  leading: Icon(
                    selected
                        ? Icons.equalizer_rounded
                        : Icons.play_circle_outline_rounded,
                  ),
                  title: Text(
                    item.subtitle ?? item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: pick,
                ),
              },
            );
          },
        );
      },
    );
  }
}

/// The channel's coming programmes.
class GuideSheet extends ConsumerWidget {
  const GuideSheet({super.key, required this.channel});

  final ChannelStream channel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final now = DateTime.now();
    final entries = [
      for (final entry in ref.watch(epgProvider(channel)).value ?? const [])
        if (entry.end.isAfter(now)) entry,
    ];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.95,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(
            'Yayın akışı · ${channel.name}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          for (final entry in entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 64,
                    child: Text(
                      formatClock(entry.start),
                      style: TextStyle(
                        color: entry.isOnAir(now) ? c.accent : c.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          entry.title,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (entry.description.isNotEmpty)
                          Text(
                            entry.description,
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Audio language, subtitles and, for films and episodes, speed.
class TracksSheet extends StatelessWidget {
  const TracksSheet({super.key, required this.player, required this.live});

  final Player player;
  final bool live;

  static const _speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    // Tracks arrive a moment after the stream opens, and change with it.
    return StreamBuilder<void>(
      stream: player.stream.tracks,
      builder: (context, _) => StreamBuilder<void>(
        stream: player.stream.track,
        builder: (context, _) => StreamBuilder<void>(
          stream: player.stream.rate,
          builder: (context, _) {
            final state = player.state;
            bool real(String id) => id != 'auto' && id != 'no';
            final audio = state.tracks.audio.where((t) => real(t.id)).toList();
            final subtitles = state.tracks.subtitle
                .where((t) => real(t.id))
                .toList();
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Choices(
                    title: 'Ses',
                    emptyLabel: 'Tek ses kanalı var',
                    choices: [
                      if (audio.length > 1)
                        for (final track in [AudioTrack.auto(), ...audio])
                          (
                            label: trackLabel(
                              track.id,
                              track.title,
                              track.language,
                            ),
                            selected: track == state.track.audio,
                            onTap: () => player.setAudioTrack(track),
                          ),
                    ],
                  ),
                  _Choices(
                    title: 'Altyazı',
                    emptyLabel: 'Bu yayında altyazı yok',
                    choices: [
                      if (subtitles.isNotEmpty)
                        for (final track in [
                          SubtitleTrack.auto(),
                          SubtitleTrack.no(),
                          ...subtitles,
                        ])
                          (
                            label: trackLabel(
                              track.id,
                              track.title,
                              track.language,
                            ),
                            selected: track == state.track.subtitle,
                            onTap: () => player.setSubtitleTrack(track),
                          ),
                    ],
                  ),
                  if (!live)
                    _Choices(
                      title: 'Hız',
                      choices: [
                        for (final speed in _speeds)
                          (
                            label: speed == 1
                                ? 'Normal'
                                : '${'$speed'.replaceFirst('.0', '').replaceFirst('.', ',')}×',
                            selected: state.rate == speed,
                            onTap: () => player.setRate(speed),
                          ),
                      ],
                    ),
                  Text(
                    live
                        ? 'Yukarı/aşağı kaydır: kanal değiştir · '
                              'Çift dokun: tam ekran'
                        : 'Kenarlara çift dokun: 10 sn atla · '
                              'Ortaya çift dokun: tam ekran',
                    style: TextStyle(color: c.textTertiary, fontSize: 12),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Choices extends StatelessWidget {
  const _Choices({
    required this.title,
    required this.choices,
    this.emptyLabel = '',
  });

  final String title;
  final String emptyLabel;
  final List<({String label, bool selected, VoidCallback onTap})> choices;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        if (choices.isEmpty)
          Text(
            emptyLabel,
            style: TextStyle(color: AppColors.of(context).textTertiary),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final choice in choices)
                ChoiceChip(
                  label: Text(choice.label),
                  selected: choice.selected,
                  onSelected: (_) => choice.onTap(),
                ),
            ],
          ),
      ],
    ),
  );
}

const _languages = {
  'tr': 'Türkçe', 'tur': 'Türkçe',
  'en': 'İngilizce', 'eng': 'İngilizce',
  'de': 'Almanca', 'ger': 'Almanca', 'deu': 'Almanca',
  'fr': 'Fransızca', 'fre': 'Fransızca', 'fra': 'Fransızca',
  'es': 'İspanyolca', 'spa': 'İspanyolca',
  'it': 'İtalyanca', 'ita': 'İtalyanca',
  'ar': 'Arapça', 'ara': 'Arapça',
  'ru': 'Rusça', 'rus': 'Rusça',
  'ku': 'Kürtçe', 'kur': 'Kürtçe',
  'az': 'Azerbaycanca', 'aze': 'Azerbaycanca',
  'nl': 'Felemenkçe', 'dut': 'Felemenkçe', 'nld': 'Felemenkçe',
  'pt': 'Portekizce', 'por': 'Portekizce',
  'ja': 'Japonca', 'jpn': 'Japonca',
  'ko': 'Korece', 'kor': 'Korece', //
};

/// "İngilizce · Commentary", or "Parça 2" for a track without any name.
String trackLabel(String id, String? title, String? language) {
  if (id == 'auto') return 'Varsayılan';
  if (id == 'no') return 'Kapalı';
  final code = language?.toLowerCase();
  final parts = [
    if (code != null && code.isNotEmpty && code != 'und')
      _languages[code] ?? code.toUpperCase(),
    if (title != null && title.trim().isNotEmpty) title.trim(),
  ];
  return parts.isEmpty ? 'Parça $id' : parts.join(' · ');
}
