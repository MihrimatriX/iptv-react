import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/models/credentials.dart';
import '../features/auth/providers/auth_provider.dart';
import '../features/demo/demo_source.dart';
import 'xtream/xtream_client.dart';
import 'xtream/xtream_models.dart';

/// Everything the screens need, whether it comes from a panel or the demo
/// data. Mirrors DataSource in apps/tv/src/data/source.ts.
abstract interface class MediaSource {
  /// Identifies the on-disk catalog; null when there is nothing to cache.
  String? get cacheKey;

  Future<AccountInfo?> account();
  Future<List<ChannelCategory>> liveCatalog();
  Future<List<EpgEntry>> shortEpg(ChannelStream channel);
  Future<List<MediaCategory<VodItem>>> movies();
  Future<List<MediaCategory<SeriesItem>>> series();
  Future<MediaDetails> details(MediaItem item);

  String liveUrl(ChannelStream channel);
  String movieUrl(VodItem item, MediaDetails? details);
  String episodeUrl(Episode episode);
}

class XtreamSource implements MediaSource {
  XtreamSource(IptvCredentials credentials)
    : _client = XtreamClient(credentials);

  final XtreamClient _client;

  @override
  String get cacheKey =>
      '${_client.credentials.apiBase}|${_client.credentials.username}';

  @override
  Future<AccountInfo?> account() => _client.account();

  @override
  Future<List<ChannelCategory>> liveCatalog() => _client.liveCatalog();

  @override
  Future<List<EpgEntry>> shortEpg(ChannelStream channel) =>
      _client.shortEpg(channel.id);

  @override
  Future<List<MediaCategory<VodItem>>> movies() => _client.movies();

  @override
  Future<List<MediaCategory<SeriesItem>>> series() => _client.series();

  @override
  Future<MediaDetails> details(MediaItem item) => switch (item) {
    VodItem() => _client.movieDetails(item.id),
    SeriesItem() => _client.seriesDetails(item.id),
  };

  @override
  String liveUrl(ChannelStream channel) => _client.liveUrl(channel.id);

  @override
  String movieUrl(VodItem item, MediaDetails? details) =>
      _client.movieUrl(item.id, details?.extension ?? item.extension);

  @override
  String episodeUrl(Episode episode) =>
      _client.episodeUrl(episode.id, episode.extension);
}

/// Null while signed out. A new account means a new source, which rebuilds
/// every catalog below it.
final mediaSourceProvider = Provider<MediaSource?>((ref) {
  final credentials = ref.watch(authProvider.select((s) => s.credentials));
  if (credentials == null) return null;
  return credentials.isDemo ? DemoSource() : XtreamSource(credentials);
});
