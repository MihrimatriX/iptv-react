import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../features/auth/models/credentials.dart';

/// Sign-in details in the Android Keystore / iOS Keychain.
///
/// Stay on flutter_secure_storage 10 until 1.0 installs are gone: 10 moves
/// their EncryptedSharedPreferences data over on first read, 11 can't read it
/// and would sign those users out.
class CredentialStore {
  const CredentialStore([this._storage = const FlutterSecureStorage()]);

  static const _kApiBase = 'iptv_api_base';
  static const _kUsername = 'iptv_username';
  static const _kPassword = 'iptv_password';
  static const _kUserAgent = 'iptv_user_agent';

  final FlutterSecureStorage _storage;

  Future<IptvCredentials?> read() async {
    final apiBase = await _storage.read(key: _kApiBase) ?? '';
    final username = await _storage.read(key: _kUsername) ?? '';
    final password = await _storage.read(key: _kPassword) ?? '';
    final userAgent = await _storage.read(key: _kUserAgent) ?? '';
    if (apiBase.isEmpty || username.isEmpty || password.isEmpty) return null;
    return IptvCredentials(
      apiBase: apiBase,
      username: username,
      password: password,
      userAgent: userAgent.isEmpty ? null : userAgent,
    );
  }

  Future<void> save(IptvCredentials credentials) async {
    await _storage.write(key: _kApiBase, value: credentials.apiBase);
    await _storage.write(key: _kUsername, value: credentials.username);
    await _storage.write(key: _kPassword, value: credentials.password);
    // Writing null deletes the key.
    await _storage.write(key: _kUserAgent, value: credentials.userAgent);
  }

  Future<void> clear() async {
    for (final key in [_kApiBase, _kUsername, _kPassword, _kUserAgent]) {
      await _storage.delete(key: key);
    }
  }
}
