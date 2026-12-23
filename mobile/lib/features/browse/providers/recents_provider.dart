import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/prefs_storage.dart';

const _maxRecents = 12;

/// Recently watched channel ids, most recent first.
class RecentsNotifier extends Notifier<List<int>> {
  @override
  List<int> build() => ref.watch(settingsRepositoryProvider).readRecents();

  Future<void> add(int streamId) async {
    if (state.isNotEmpty && state.first == streamId) return;
    state = [
      streamId,
      ...state.where((id) => id != streamId),
    ].take(_maxRecents).toList();
    await ref.read(settingsRepositoryProvider).writeRecents(state);
  }
}

final recentsProvider = NotifierProvider<RecentsNotifier, List<int>>(
  RecentsNotifier.new,
);
