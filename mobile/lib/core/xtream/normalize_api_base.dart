/// Xtream panel host → player_api.php endpoint. Bare host:port often returns 401.
/// Mirrors packages/core/src/normalizeApiBase.ts.
String normalizeXtreamApiBase(String apiBase) {
  var text = apiBase.trim();
  if (text.isEmpty) throw FormatException('Sunucu adresi gerekli', apiBase);
  // "panel.example:8080" would parse with "panel.example" as the scheme.
  if (!RegExp(r'^[a-z][a-z0-9+.-]*://', caseSensitive: false).hasMatch(text)) {
    text = 'http://$text';
  }
  final uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty) {
    throw FormatException('Geçersiz sunucu adresi', apiBase);
  }
  var path = uri.path.replaceAll(RegExp(r'/+$'), '');
  if (!RegExp(r'\.php$', caseSensitive: false).hasMatch(path)) {
    path = '$path/player_api.php';
  }
  // Built from parts: Uri.replace(query: '') would leave a trailing "?#".
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: path,
  ).toString();
}

/// Splits an M3U link (get.php?username=…&password=…) into sign-in fields.
({String server, String username, String password})? parseM3uLink(String text) {
  final uri = Uri.tryParse(text.trim());
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;
  final username = uri.queryParameters['username'];
  final password = uri.queryParameters['password'];
  if (username == null || password == null) return null;
  if (username.isEmpty || password.isEmpty) return null;
  return (
    server: '${uri.scheme}://${uri.authority}',
    username: username,
    password: password,
  );
}
