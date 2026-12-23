import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/media_source.dart';
import '../../../core/search.dart';
import '../../../core/storage/catalog_cache.dart';
import '../../../core/xtream/xtream_client.dart';
import '../../../core/xtream/xtream_models.dart';
import 'favorites_provider.dart';
import 'recents_provider.dart';

const catalogCacheTtl = Duration(minutes: 5);

final catalogCacheProvider = Provider<CatalogCache>((ref) => CatalogCache());

class CatalogState {
  const CatalogState({
    this.categories = const [],
    this.isLoading = false,
    this.isRefreshing = false,
    this.error,
  });

  final List<ChannelCategory> categories;

  /// First load: nothing to show yet.
  final bool isLoading;

  /// Channels are on screen while a newer list is on its way.
  final bool isRefreshing;
  final String? error;
}

/// Live channels: the cached list first, then the panel's when it is stale.
class CatalogNotifier extends Notifier<CatalogState> {
  /// Bumped on every load, so an answer for an older account or an older
  /// refresh is dropped.
  int _run = 0;

  @override
  CatalogState build() {
    final source = ref.watch(mediaSourceProvider);
    _run++;
    if (source == null) return const CatalogState();
    Future.microtask(() => _load(source));
    return const CatalogState(isLoading: true);
  }

  Future<void> _load(MediaSource source, {bool force = false}) async {
    final run = ++_run;
    bool stale() => !ref.mounted || run != _run;

    final cache = ref.read(catalogCacheProvider);
    final key = source.cacheKey;
    if (!force && key != null) {
      final cached = await cache.read(key);
      if (stale()) return;
      if (cached != null) {
        final fresh =
            DateTime.now().difference(cached.savedAt) < catalogCacheTtl;
        state = CatalogState(
          categories: cached.categories,
          isRefreshing: !fresh,
        );
        if (fresh) return;
      }
    }

    try {
      final categories = await source.liveCatalog();
      if (stale()) return;
      state = CatalogState(categories: categories);
      if (key != null) await cache.write(key, categories);
    } catch (e) {
      if (stale()) return;
      state = CatalogState(
        categories: state.categories,
        error: e is XtreamApiException ? e.message : 'Kanallar yüklenemedi: $e',
      );
    }
  }

  Future<void> refresh() async {
    final source = ref.read(mediaSourceProvider);
    if (source == null) return;
    state = CatalogState(
      categories: state.categories,
      isLoading: state.categories.isEmpty,
      isRefreshing: state.categories.isNotEmpty,
    );
    await _load(source, force: true);
  }

  Future<void> clearCache() => ref.read(catalogCacheProvider).clear();
}

final catalogProvider = NotifierProvider<CatalogNotifier, CatalogState>(
  CatalogNotifier.new,
);

final allChannelsProvider = Provider<List<ChannelStream>>((ref) {
  final categories = ref.watch(catalogProvider.select((s) => s.categories));
  return [for (final category in categories) ...category.streams];
});

/// Recently watched channels that still exist in the catalog.
final recentStreamsProvider = Provider<List<ChannelStream>>((ref) {
  final ids = ref.watch(recentsProvider);
  if (ids.isEmpty) return const [];
  final byId = {for (final s in ref.watch(allChannelsProvider)) s.id: s};
  return [for (final id in ids) ?byId[id]];
});

final favoriteStreamsProvider = Provider<List<ChannelStream>>((ref) {
  final favorites = ref.watch(favoriteChannelsProvider);
  if (favorites.isEmpty) return const [];
  // A set: panels list some channels in more than one category.
  final streams = {
    for (final s in ref.watch(allChannelsProvider))
      if (favorites.contains(s.id)) s,
  }.toList();
  sortByName(streams, (channel) => channel.name);
  return streams;
});

/// Now and next for one channel; kept for five minutes while zapping around.
final epgProvider = FutureProvider.autoDispose
    .family<List<EpgEntry>, ChannelStream>((ref, channel) async {
      final source = ref.watch(mediaSourceProvider);
      if (source == null) return const [];
      final entries = await source.shortEpg(channel);
      ref.cacheFor(const Duration(minutes: 5));
      return entries;
    });

extension on Ref {
  void cacheFor(Duration duration) {
    final link = keepAlive();
    // Expires even while on screen, so a channel left open gets its next
    // programmes.
    final timer = Timer(duration, () {
      link.close();
      invalidateSelf();
    });
    onDispose(timer.cancel);
  }
}
