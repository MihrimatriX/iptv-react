import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format.dart';
import '../../../core/media_source.dart';
import '../../../core/storage/prefs_storage.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/xtream/xtream_models.dart';
import '../../browse/providers/favorites_provider.dart';
import '../../player/play_queue.dart';
import '../providers/library_provider.dart';
import '../widgets/poster.dart';

/// Film or series page: artwork, facts, play/resume and, for series, episodes.
class DetailsScreen extends ConsumerStatefulWidget {
  const DetailsScreen({super.key, required this.item});

  final MediaItem item;

  @override
  ConsumerState<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends ConsumerState<DetailsScreen> {
  /// Null until picked; then the season with the resumable episode is shown.
  int? _seasonNumber;

  MediaItem get _item => widget.item;

  void _play(PlayQueue Function(MediaSource source) queue) {
    final source = ref.read(mediaSourceProvider);
    if (source != null) context.push('/player', extra: queue(source));
  }

  void _playMovie(VodItem item, MediaDetails? details) =>
      _play((source) => PlayQueue.movie(source, item, details));

  void _playEpisode(SeriesItem item, MediaDetails details, Episode episode) =>
      _play(
        (source) => PlayQueue.episodes(source, item, details.seasons, episode),
      );

  @override
  Widget build(BuildContext context) {
    final details = ref.watch(detailsProvider(_item));
    final d = details.value;
    final resume = ref.watch(resumeProvider);
    final c = AppColors.of(context);
    final item = _item;

    return Scaffold(
      backgroundColor: c.background,
      body: CustomScrollView(
        slivers: [
          _Backdrop(item: item, details: d),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            sliver: SliverList.list(
              children: [
                _Heading(item: item, details: d),
                const SizedBox(height: 18),
                switch (item) {
                  VodItem() => _movieActions(item, d, resume),
                  SeriesItem() => _seriesActions(item, d, resume),
                },
                if (details.hasError) ...[
                  const SizedBox(height: 12),
                  ErrorState(
                    message: '${details.error}',
                    onRetry: () => ref.invalidate(detailsProvider(item)),
                  ),
                ],
                if (d?.plot ?? (item is SeriesItem ? item.plot : null)
                    case final plot?) ...[
                  const SizedBox(height: 18),
                  Text(
                    plot,
                    style: TextStyle(
                      color: c.textSecondary,
                      height: 1.5,
                      fontSize: 15,
                    ),
                  ),
                ],
                if (d?.director case final director?)
                  _Credit(label: 'Yönetmen', names: director),
                if (d?.cast case final cast?)
                  _Credit(label: 'Oyuncular', names: cast),
                const SizedBox(height: 24),
              ],
            ),
          ),
          if (item is SeriesItem) ..._episodeSlivers(item, details, resume),
          SliverPadding(
            padding: EdgeInsets.only(
              bottom: 24 + MediaQuery.paddingOf(context).bottom,
            ),
          ),
        ],
      ),
    );
  }

  // ---- Film ----

  Widget _movieActions(
    VodItem item,
    MediaDetails? details,
    Map<String, ResumeEntry> resume,
  ) {
    final key = movieKey(item.id);
    final entry = resume[key];
    return _Actions(
      item: item,
      playLabel: entry == null
          ? 'Oynat'
          : 'Devam et · ${formatPosition(entry.position)}',
      onPlay: () => _playMovie(item, details),
      onRestart: entry == null
          ? null
          : () async {
              await ref.read(resumeProvider.notifier).remove(key);
              _playMovie(item, details);
            },
    );
  }

  // ---- Series ----

  /// The episode left unfinished most recently, else the first one.
  Episode? _nextEpisode(
    MediaDetails? details,
    Map<String, ResumeEntry> resume,
  ) {
    Episode? first;
    Episode? latest;
    DateTime? latestAt;
    for (final season in details?.seasons ?? const <Season>[]) {
      for (final episode in season.episodes) {
        first ??= episode;
        final at = resume[episodeKey(episode.id)]?.savedAt;
        if (at != null && (latestAt == null || at.isAfter(latestAt))) {
          latest = episode;
          latestAt = at;
        }
      }
    }
    return latest ?? first;
  }

  Widget _seriesActions(
    SeriesItem item,
    MediaDetails? details,
    Map<String, ResumeEntry> resume,
  ) {
    final next = _nextEpisode(details, resume);
    final started = next != null && resume.containsKey(episodeKey(next.id));
    return _Actions(
      item: item,
      playLabel: next == null
          ? 'Oynat'
          : '${started ? 'Devam et' : 'Oynat'} · S${next.season} B${next.number}',
      onPlay: next == null || details == null
          ? null
          : () => _playEpisode(item, details, next),
    );
  }

  List<Widget> _episodeSlivers(
    SeriesItem item,
    AsyncValue<MediaDetails> details,
    Map<String, ResumeEntry> resume,
  ) {
    final d = details.value;
    if (d == null) {
      return [
        if (details.isLoading)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
      ];
    }
    if (d.seasons.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Text(
            'Bu dizi için bölüm bulunamadı.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.of(context).textTertiary),
          ),
        ),
      ];
    }
    final wanted = _seasonNumber ?? _nextEpisode(d, resume)?.season;
    final season = d.seasons.firstWhere(
      (s) => s.number == wanted,
      orElse: () => d.seasons.first,
    );
    return [
      if (d.seasons.length > 1)
        SliverToBoxAdapter(
          child: SizedBox(
            height: 40,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              itemCount: d.seasons.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) => ChoiceChip(
                label: Text(d.seasons[i].name),
                selected: d.seasons[i] == season,
                onSelected: (_) =>
                    setState(() => _seasonNumber = d.seasons[i].number),
              ),
            ),
          ),
        ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        sliver: SliverList.builder(
          itemCount: season.episodes.length,
          itemBuilder: (context, i) {
            final episode = season.episodes[i];
            return _EpisodeTile(
              episode: episode,
              progress: resume[episodeKey(episode.id)]?.progress,
              onTap: () => _playEpisode(item, d, episode),
            );
          },
        ),
      ),
    ];
  }
}

class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.item, required this.details});

  final MediaItem item;
  final MediaDetails? details;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final size = MediaQuery.sizeOf(context);
    return SliverAppBar(
      pinned: true,
      backgroundColor: c.background,
      surfaceTintColor: Colors.transparent,
      expandedHeight: (size.width * 9 / 16).clamp(180.0, size.height * 0.45),
      leading: IconButton(
        tooltip: 'Geri',
        style: IconButton.styleFrom(
          backgroundColor: Colors.black.withValues(alpha: 0.45),
          foregroundColor: Colors.white,
        ),
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: [
            Artwork(
              name: item.name,
              url: details?.backdrop ?? details?.poster ?? item.poster,
              cacheWidth: size.width,
              fontSize: 56,
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [c.background.withValues(alpha: 0), c.background],
                  stops: const [0.45, 1],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.item, required this.details});

  final MediaItem item;
  final MediaDetails? details;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final item = this.item;
    final series = item is SeriesItem ? item : null;
    final rating = details?.rating ?? item.rating;
    final seasons = details?.seasons.length ?? 0;
    final facts = [
      ?yearOf(details?.releaseDate ?? series?.releaseDate),
      ?formatRuntime(details?.duration),
      if (seasons > 0) '$seasons sezon',
      if (rating != null) '★ ${rating.toStringAsFixed(1)}',
      ?(details?.genre ?? series?.genre),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 96,
            height: 144,
            child: Artwork(
              name: item.name,
              url: details?.poster ?? item.poster,
              cacheWidth: 96,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                details?.title ?? item.name,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                facts.join('  ·  '),
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Actions extends ConsumerWidget {
  const _Actions({
    required this.item,
    required this.playLabel,
    required this.onPlay,
    this.onRestart,
  });

  final MediaItem item;
  final String playLabel;
  final VoidCallback? onPlay;
  final VoidCallback? onRestart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final isFavorite = ref.watch(
      favoriteMediaProvider.select((f) => f[item.kind]!.contains(item.id)),
    );
    final outlined = IconButton.styleFrom(
      minimumSize: const Size.square(48),
      side: BorderSide(color: c.border),
    );
    return Row(
      children: [
        Expanded(
          child: ElevatedButton.icon(
            onPressed: onPlay,
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(playLabel, maxLines: 1, overflow: TextOverflow.fade),
          ),
        ),
        if (onRestart != null) ...[
          const SizedBox(width: 10),
          IconButton(
            tooltip: 'Baştan başlat',
            style: outlined,
            onPressed: onRestart,
            icon: const Icon(Icons.replay_rounded),
          ),
        ],
        const SizedBox(width: 10),
        IconButton(
          tooltip: isFavorite ? 'Favorilerden çıkar' : 'Favorilere ekle',
          style: outlined,
          onPressed: () {
            HapticFeedback.lightImpact();
            ref.read(favoriteMediaProvider.notifier).toggle(item);
          },
          icon: Icon(
            isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            color: isFavorite ? c.danger : null,
          ),
        ),
      ],
    );
  }
}

class _Credit extends StatelessWidget {
  const _Credit({required this.label, required this.names});

  final String label;
  final String names;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text.rich(
        TextSpan(
          text: '$label  ',
          style: TextStyle(color: c.textTertiary, fontSize: 13),
          children: [
            TextSpan(
              text: names,
              style: TextStyle(color: c.textPrimary),
            ),
          ],
        ),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _EpisodeTile extends StatelessWidget {
  const _EpisodeTile({
    required this.episode,
    required this.progress,
    required this.onTap,
  });

  final Episode episode;
  final double? progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final facts = [
      '${episode.number}. Bölüm',
      ?formatRuntime(episode.duration),
    ];
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 120,
                height: 68,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Artwork(
                      name: '${episode.number}',
                      url: episode.still,
                      cacheWidth: 120,
                      fontSize: 22,
                    ),
                    if (progress case final progress?)
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 4,
                          backgroundColor: Colors.black54,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    episode.title.isEmpty
                        ? '${episode.number}. Bölüm'
                        : episode.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    facts.join(' · '),
                    style: TextStyle(color: c.textTertiary, fontSize: 12),
                  ),
                  if (episode.plot case final plot?)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        plot,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.textSecondary, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
