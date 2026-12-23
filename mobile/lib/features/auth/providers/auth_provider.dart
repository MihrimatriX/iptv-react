import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/prefs_storage.dart';
import '../../../core/storage/secure_storage.dart';
import '../../../core/xtream/normalize_api_base.dart';
import '../../../core/xtream/xtream_client.dart';
import '../models/credentials.dart';

final credentialStoreProvider = Provider<CredentialStore>(
  (ref) => const CredentialStore(),
);

/// Checks an account before it is saved. Overridden in tests.
final credentialCheckProvider =
    Provider<Future<void> Function(IptvCredentials)>(
      (ref) =>
          (credentials) => XtreamClient(credentials).account(),
    );

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState {
  const AuthState({
    required this.status,
    this.credentials,
    this.error,
    this.isBusy = false,
  });

  const AuthState.signedIn(IptvCredentials this.credentials)
    : status = AuthStatus.authenticated,
      error = null,
      isBusy = false;

  const AuthState.signedOut({this.error, this.isBusy = false})
    : status = AuthStatus.unauthenticated,
      credentials = null;

  final AuthStatus status;
  final IptvCredentials? credentials;
  final String? error;
  final bool isBusy;

  bool get isDemo => credentials?.isDemo == true;
}

class AuthNotifier extends Notifier<AuthState> {
  SettingsRepository get _settings => ref.read(settingsRepositoryProvider);
  CredentialStore get _store => ref.read(credentialStoreProvider);

  @override
  AuthState build() {
    // The demo flag is readable at once; no splash needed.
    if (_settings.readDemoSession()) {
      return const AuthState.signedIn(IptvCredentials.demo);
    }
    _restore();
    return const AuthState(status: AuthStatus.unknown);
  }

  Future<void> _restore() async {
    IptvCredentials? saved;
    try {
      saved = await _store.read();
    } catch (_) {
      // Unreadable keystore (e.g. a backup from another phone): sign in again.
    }
    if (!ref.mounted || state.status != AuthStatus.unknown) return;
    state = saved == null
        ? const AuthState.signedOut()
        : AuthState.signedIn(saved);
  }

  /// UI showcase without an account.
  Future<void> enterDemo() async {
    await _store.clear();
    await _settings.writeDemoSession(true);
    state = const AuthState.signedIn(IptvCredentials.demo);
  }

  Future<bool> login({
    required String apiBase,
    required String username,
    required String password,
    String? userAgent,
  }) async {
    state = const AuthState.signedOut(isBusy: true);
    try {
      final agent = userAgent?.trim() ?? '';
      final credentials = IptvCredentials(
        apiBase: normalizeXtreamApiBase(apiBase),
        username: username.trim(),
        password: password,
        userAgent: agent.isEmpty ? null : agent,
      );
      // Before saving, so a typo doesn't land on an empty screen.
      await ref.read(credentialCheckProvider)(credentials);
      await _settings.writeDemoSession(false);
      await _store.save(credentials);
      state = AuthState.signedIn(credentials);
      return true;
    } on FormatException catch (e) {
      state = AuthState.signedOut(error: e.message);
    } on XtreamApiException catch (e) {
      state = AuthState.signedOut(error: e.message);
    } catch (e) {
      state = AuthState.signedOut(error: 'Giriş başarısız: $e');
    }
    return false;
  }

  Future<void> logout() async {
    await _store.clear();
    await _settings.writeDemoSession(false);
    state = const AuthState.signedOut();
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
