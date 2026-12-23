import '../../core/media_source.dart';
import '../../core/xtream/xtream_models.dart';
import '../library/providers/library_provider.dart';

/// One thing the player can open.
class PlayItem {
  const PlayItem({
    required this.key,
    required this.title,
    required this.url,
    this.subtitle,
    this.channel,
    this.seriesId,
  });

  /// Stable id for the resume position, e.g. "movie:42".
  final String key;
  final String title;
  final String? subtitle;
  final String url;

  /// Set for live channels only.
  final ChannelStream? channel;
  final int? seriesId;

  bool get isLive => channel != null;
}

/// What next/previous step through. Items are built on demand: a category can
/// hold thousands of channels.
class PlayQueue {
  const PlayQueue({
    required this.length,
    required this.index,
    required this.itemAt,
    this.wraps = false,
  });

  final int length;
  final int index;
  final PlayItem Function(int index) itemAt;

  /// Channels go round; episodes stop at the last one.
  final bool wraps;

  /// Index [delta] steps from [from], or null past either end.
  int? step(int from, int delta) {
    if (length < 2) return null;
    final next = from + delta;
    if (wraps) return (next + length) % length;
    return next < 0 || next >= length ? null : next;
  }

  factory PlayQueue.live(
    MediaSource source,
    List<ChannelStream> channels,
    ChannelStream start,
  ) {
    final index = channels.indexOf(start);
    return PlayQueue(
      length: channels.length,
      index: index < 0 ? 0 : index,
      wraps: true,
      itemAt: (i) => PlayItem(
        key: 'live:${channels[i].id}',
        title: channels[i].name,
        url: source.liveUrl(channels[i]),
        channel: channels[i],
      ),
    );
  }

  factory PlayQueue.movie(
    MediaSource source,
    VodItem item,
    MediaDetails? details,
  ) => PlayQueue(
    length: 1,
    index: 0,
    itemAt: (_) => PlayItem(
      key: movieKey(item.id),
      title: details?.title ?? item.name,
      url: source.movieUrl(item, details),
    ),
  );

  /// Runs on into the next season.
  factory PlayQueue.episodes(
    MediaSource source,
    SeriesItem series,
    List<Season> seasons,
    Episode start,
  ) {
    final episodes = [for (final season in seasons) ...season.episodes];
    return PlayQueue(
      length: episodes.length,
      index: episodes.indexOf(start),
      itemAt: (i) {
        final episode = episodes[i];
        return PlayItem(
          key: episodeKey(episode.id),
          title: series.name,
          subtitle: episodeLabel(episode),
          url: source.episodeUrl(episode),
          seriesId: series.id,
        );
      },
    );
  }
}

/// "S1 B3 · Sır". Some panels put the whole "Dizi - S01E03" in the title.
String episodeLabel(Episode episode) {
  final code = 'S${episode.season} B${episode.number}';
  return episode.title.isEmpty ? code : '$code · ${episode.title}';
}
