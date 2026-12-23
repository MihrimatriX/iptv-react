import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../xtream/xtream_models.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden');
});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository(ref.watch(sharedPreferencesProvider));
});

/// Where a film or an episode was left.
class ResumeEntry {
  const ResumeEntry({
    required this.position,
    required this.duration,
    required this.savedAt,
    this.seriesId,
  });

  final Duration position;
  final Duration duration;
  final DateTime savedAt;

  /// Set for episodes, so the series can be listed under "İzlemeye devam et".
  final int? seriesId;

  double get progress => duration.inSeconds == 0
      ? 0
      : (position.inSeconds / duration.inSeconds).clamp(0.0, 1.0);

  static ResumeEntry? fromJson(Object? json) {
    if (json is! Map) return null;
    final position = json['p'], duration = json['d'], savedAt = json['at'];
    if (position is! int || duration is! int || savedAt is! int) return null;
    return ResumeEntry(
      position: Duration(seconds: position),
      duration: Duration(seconds: duration),
      savedAt: DateTime.fromMillisecondsSinceEpoch(savedAt),
      seriesId: json['s'] as int?,
    );
  }

  Map<String, Object?> toJson() => {
    'p': position.inSeconds,
    'd': duration.inSeconds,
    'at': savedAt.millisecondsSinceEpoch,
    's': ?seriesId,
  };
}

/// Typed on-device settings + browse/player prefs (shared_preferences).
/// Credentials stay in CredentialStore / flutter_secure_storage.
class SettingsRepository {
  SettingsRepository(this._prefs);

  final SharedPreferences _prefs;

  static const _kThemeMode = 'iptv_theme_mode';
  static const _kLastCategoryId = 'iptv_last_category_id';
  static const _kWakeLock = 'iptv_player_wake_lock';
  static const _kDemoSession = 'iptv_demo_session';
  static const _kFavoriteChannels = 'iptv_favorite_stream_ids';
  static const _kFavoriteMedia = {
    MediaKind.movie: 'iptv_favorite_movie_ids',
    MediaKind.series: 'iptv_favorite_series_ids',
  };
  static const _kRecents = 'iptv_recent_stream_ids';
  static const _kResume = 'iptv_resume';

  /// 1.0 kept the whole catalog here, stream URLs with the password included.
  Future<void> removeLegacyCatalog() async {
    await _prefs.remove('iptv_catalog_cache_payload');
    await _prefs.remove('iptv_catalog_cache_at');
  }

  // --- Theme ---

  ThemeMode readThemeMode() => switch (_prefs.getString(_kThemeMode)) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  Future<void> writeThemeMode(ThemeMode mode) =>
      _prefs.setString(_kThemeMode, mode.name);

  // --- Browse ---

  String? readLastCategoryId() => _prefs.getString(_kLastCategoryId);

  Future<void> writeLastCategoryId(String? id) async {
    if (id == null || id.isEmpty) {
      await _prefs.remove(_kLastCategoryId);
    } else {
      await _prefs.setString(_kLastCategoryId, id);
    }
  }

  // --- Player ---

  bool readWakeLockEnabled() => _prefs.getBool(_kWakeLock) ?? true;

  Future<void> writeWakeLockEnabled(bool enabled) =>
      _prefs.setBool(_kWakeLock, enabled);

  Map<String, ResumeEntry> readResume() {
    final raw = _prefs.getString(_kResume);
    if (raw == null) return const {};
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final MapEntry(:key, :value) in json.entries)
          key: ?ResumeEntry.fromJson(value),
      };
    } catch (_) {
      return const {};
    }
  }

  Future<void> writeResume(Map<String, ResumeEntry> entries) =>
      _prefs.setString(_kResume, jsonEncode(entries));

  // --- Demo flag (session restore hint; not credentials) ---

  bool readDemoSession() => _prefs.getBool(_kDemoSession) ?? false;

  Future<void> writeDemoSession(bool active) =>
      _prefs.setBool(_kDemoSession, active);

  // --- Id lists ---

  List<int> _readIds(String key) => (_prefs.getStringList(key) ?? const [])
      .map(int.tryParse)
      .whereType<int>()
      .toList();

  Future<void> _writeIds(String key, Iterable<int> ids) =>
      _prefs.setStringList(key, ids.map((id) => '$id').toList());

  Set<int> readFavoriteChannels() => _readIds(_kFavoriteChannels).toSet();

  Future<void> writeFavoriteChannels(Set<int> ids) =>
      _writeIds(_kFavoriteChannels, ids);

  Set<int> readFavoriteMedia(MediaKind kind) =>
      _readIds(_kFavoriteMedia[kind]!).toSet();

  Future<void> writeFavoriteMedia(MediaKind kind, Set<int> ids) =>
      _writeIds(_kFavoriteMedia[kind]!, ids);

  /// Recently watched channels, most recent first.
  List<int> readRecents() => _readIds(_kRecents);

  Future<void> writeRecents(List<int> ids) => _writeIds(_kRecents, ids);
}
