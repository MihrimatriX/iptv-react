import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/prefs_storage.dart';

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ref.watch(settingsRepositoryProvider).readThemeMode();

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    await ref.read(settingsRepositoryProvider).writeThemeMode(mode);
  }
}

final wakeLockEnabledProvider = NotifierProvider<WakeLockNotifier, bool>(
  WakeLockNotifier.new,
);

class WakeLockNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsRepositoryProvider).readWakeLockEnabled();

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    await ref.read(settingsRepositoryProvider).writeWakeLockEnabled(enabled);
  }
}

final lastCategoryIdProvider = NotifierProvider<LastCategoryNotifier, String?>(
  LastCategoryNotifier.new,
);

class LastCategoryNotifier extends Notifier<String?> {
  @override
  String? build() => ref.watch(settingsRepositoryProvider).readLastCategoryId();

  Future<void> setCategoryId(String? id) async {
    state = id;
    await ref.read(settingsRepositoryProvider).writeLastCategoryId(id);
  }
}
