import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/prefs_storage.dart';
import '../../../core/xtream/xtream_models.dart';

Set<int> _toggled(Set<int> ids, int id) =>
    ids.contains(id) ? ({...ids}..remove(id)) : {...ids, id};

class FavoriteChannelsNotifier extends Notifier<Set<int>> {
  @override
  Set<int> build() =>
      ref.watch(settingsRepositoryProvider).readFavoriteChannels();

  Future<void> toggle(int id) async {
    state = _toggled(state, id);
    await ref.read(settingsRepositoryProvider).writeFavoriteChannels(state);
  }
}

final favoriteChannelsProvider =
    NotifierProvider<FavoriteChannelsNotifier, Set<int>>(
      FavoriteChannelsNotifier.new,
    );

/// Favourite films and series; ids of the two kinds can collide.
class FavoriteMediaNotifier extends Notifier<Map<MediaKind, Set<int>>> {
  @override
  Map<MediaKind, Set<int>> build() {
    final settings = ref.watch(settingsRepositoryProvider);
    return {
      for (final kind in MediaKind.values)
        kind: settings.readFavoriteMedia(kind),
    };
  }

  Future<void> toggle(MediaItem item) async {
    final next = _toggled(state[item.kind]!, item.id);
    state = {...state, item.kind: next};
    await ref
        .read(settingsRepositoryProvider)
        .writeFavoriteMedia(item.kind, next);
  }
}

final favoriteMediaProvider =
    NotifierProvider<FavoriteMediaNotifier, Map<MediaKind, Set<int>>>(
      FavoriteMediaNotifier.new,
    );
