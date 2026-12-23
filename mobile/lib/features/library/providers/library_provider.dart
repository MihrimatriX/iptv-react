import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/media_source.dart';
import '../../../core/storage/prefs_storage.dart';
import '../../../core/xtream/xtream_models.dart';
import '../../browse/providers/favorites_provider.dart';

/// All films (or series) by category. Loaded when first shown and kept for the
/// session: these lists are the largest thing a panel sends.
final libraryProvider =
    FutureProvider.family<List<MediaCategory<MediaItem>>, MediaKind>((
      ref,
      kind,
    ) async {
      final source = ref.watch(mediaSourceProvider);
      if (source == null) return const [];
      return switch (kind) {
        MediaKind.movie => await source.movies(),
        MediaKind.series => await source.series(),
      };
    });

final detailsProvider = FutureProvider.autoDispose
    .family<MediaDetails, MediaItem>((ref, item) async {
      final source = ref.watch(mediaSourceProvider);
      if (source == null) return const MediaDetails();
      return source.details(item);
    });

final accountProvider = FutureProvider.autoDispose<AccountInfo?>(
  (ref) async => ref.watch(mediaSourceProvider)?.account(),
);

final _itemsByIdProvider = Provider.family<Map<int, MediaItem>, MediaKind>((
  ref,
  kind,
) {
  final categories = ref.watch(libraryProvider(kind)).value ?? const [];
  return {
    for (final category in categories)
      for (final item in category.items) item.id: item,
  };
});

final favoriteItemsProvider = Provider.family<List<MediaItem>, MediaKind>((
  ref,
  kind,
) {
  final ids = ref.watch(favoriteMediaProvider.select((f) => f[kind]!));
  // Don't download the whole library just to show an empty section.
  if (ids.isEmpty) return const [];
  final byId = ref.watch(_itemsByIdProvider(kind));
  return [for (final id in ids.toList().reversed) ?byId[id]];
});

// ---- Resume positions ----

String movieKey(int id) => 'movie:$id';
String episodeKey(int id) => 'episode:$id';

const _maxResumeEntries = 200;

class ResumeNotifier extends Notifier<Map<String, ResumeEntry>> {
  @override
  Map<String, ResumeEntry> build() =>
      ref.watch(settingsRepositoryProvider).readResume();

  /// Remembers a position, or forgets the title once it is practically over.
  Future<void> save(
    String key,
    Duration position,
    Duration duration, {
    int? seriesId,
  }) {
    // Not worth resuming the first seconds, nor the credits.
    if (position < const Duration(seconds: 30)) return Future.value();
    if (position > duration - const Duration(seconds: 60)) return remove(key);
    final next = {
      ...state,
      key: ResumeEntry(
        position: position,
        duration: duration,
        savedAt: DateTime.now(),
        seriesId: seriesId,
      ),
    };
    if (next.length > _maxResumeEntries) {
      final oldest = next.entries.reduce(
        (a, b) => a.value.savedAt.isBefore(b.value.savedAt) ? a : b,
      );
      next.remove(oldest.key);
    }
    return _set(next);
  }

  Future<void> remove(String key) {
    if (!state.containsKey(key)) return Future.value();
    return _set({...state}..remove(key));
  }

  Future<void> _set(Map<String, ResumeEntry> next) {
    state = next;
    return ref.read(settingsRepositoryProvider).writeResume(next);
  }
}

final resumeProvider =
    NotifierProvider<ResumeNotifier, Map<String, ResumeEntry>>(
      ResumeNotifier.new,
    );

/// "İzlemeye devam et": started films, or series with a started episode.
final continueWatchingProvider =
    Provider.family<List<(MediaItem, double)>, MediaKind>((ref, kind) {
      final entries = ref.watch(resumeProvider).entries.toList()
        ..sort((a, b) => b.value.savedAt.compareTo(a.value.savedAt));
      if (entries.isEmpty) return const [];
      final byId = ref.watch(_itemsByIdProvider(kind));
      final seen = <int>{};
      return [
        for (final MapEntry(:key, :value) in entries)
          if (switch (kind) {
                MediaKind.series => value.seriesId,
                MediaKind.movie =>
                  key.startsWith('movie:')
                      ? int.tryParse(key.substring(6))
                      : null,
              }
              case final id? when byId.containsKey(id) && seen.add(id))
            (byId[id]!, value.progress),
      ];
    });
