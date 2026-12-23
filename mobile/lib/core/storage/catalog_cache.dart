import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path_provider/path_provider.dart';

import '../xtream/xtream_models.dart';

/// The live catalog on disk, so the app opens with channels instead of a
/// spinner. A file rather than shared_preferences: big panels run to several
/// megabytes, and preferences are loaded whole before the first frame.
class CatalogCache {
  CatalogCache({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationCacheDirectory;

  final Future<Directory> Function() _directory;

  Future<File> _file() async =>
      File('${(await _directory()).path}/live_catalog.json');

  /// Null when there is nothing usable for [account].
  Future<({List<ChannelCategory> categories, DateTime savedAt})?> read(
    String account,
  ) async {
    try {
      final path = (await _file()).path;
      return await _decodeInBackground(path, account);
    } catch (_) {
      return null; // missing, half-written or from another version
    }
  }

  Future<void> write(String account, List<ChannelCategory> categories) async {
    try {
      final path = (await _file()).path;
      final now = DateTime.now().millisecondsSinceEpoch;
      await _encodeInBackground(path, account, now, categories);
    } on FileSystemException {
      // Storage full: the next start just loads from the panel.
    }
  }

  Future<void> clear() async {
    try {
      await (await _file()).delete();
    } on FileSystemException {
      // Already gone.
    }
  }

  // Static so the isolate closures can't capture this object.

  static Future<({List<ChannelCategory> categories, DateTime savedAt})?>
  _decodeInBackground(String path, String account) => Isolate.run(() {
    final json =
        jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
    if (json['account'] != account) return null;
    return (
      categories: (json['categories'] as List<dynamic>)
          .map((e) => ChannelCategory.fromJson(e as Map<String, dynamic>))
          .toList(),
      savedAt: DateTime.fromMillisecondsSinceEpoch(json['savedAt'] as int),
    );
  });

  static Future<void> _encodeInBackground(
    String path,
    String account,
    int savedAt,
    List<ChannelCategory> categories,
  ) => Isolate.run(() {
    // Rename is atomic: a killed app never leaves half a file behind.
    File('$path.tmp')
      ..writeAsStringSync(
        jsonEncode({
          'account': account,
          'savedAt': savedAt,
          'categories': categories,
        }),
      )
      ..renameSync(path);
  });
}
