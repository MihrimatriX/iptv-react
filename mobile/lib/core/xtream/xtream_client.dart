import 'dart:isolate';

import 'package:dio/dio.dart';

import '../../features/auth/models/credentials.dart';
import 'normalize_api_base.dart';
import 'xtream_models.dart';
import 'xtream_parser.dart';

export 'xtream_parser.dart' show XtreamApiException;

/// Talks to one account's player_api.php. Bodies are parsed off the UI
/// isolate: big panels return megabytes of JSON, and parsing them on the main
/// one froze the whole app, player controls included.
class XtreamClient {
  XtreamClient(IptvCredentials credentials, {Dio? dio})
    : credentials = credentials.copyWith(
        apiBase: normalizeXtreamApiBase(credentials.apiBase),
      ),
      _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 45),
              responseType: ResponseType.plain,
              validateStatus: (_) => true,
            ),
          );

  final IptvCredentials credentials;
  final Dio _dio;

  static const _defaultUserAgent =
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';

  // ---- Account ----

  Future<AccountInfo> account() async => parseAccount(await _fetch(const {}));

  // ---- Lists ----

  Future<List<ChannelCategory>> liveCatalog() =>
      _fetchPair('get_live_categories', 'get_live_streams', parseLiveCatalog);

  Future<List<MediaCategory<VodItem>>> movies() =>
      _fetchPair('get_vod_categories', 'get_vod_streams', parseMovies);

  Future<List<MediaCategory<SeriesItem>>> series() =>
      _fetchPair('get_series_categories', 'get_series', parseSeries);

  // ---- Details ----

  Future<MediaDetails> movieDetails(int id) async => parseMovieDetails(
    await _fetch({'action': 'get_vod_info', 'vod_id': '$id'}),
  );

  Future<MediaDetails> seriesDetails(int id) async {
    final body = await _fetch({
      'action': 'get_series_info',
      'series_id': '$id',
    });
    return Isolate.run(() => parseSeriesDetails(body));
  }

  Future<List<EpgEntry>> shortEpg(int streamId, {int limit = 12}) async =>
      parseEpg(
        await _fetch({
          'action': 'get_short_epg',
          'stream_id': '$streamId',
          'limit': '$limit',
        }),
      );

  // ---- Stream URLs ----

  String liveUrl(int id) => _streamUrl('live', id, 'm3u8');

  String movieUrl(int id, String extension) =>
      _streamUrl('movie', id, extension);

  String episodeUrl(int id, String extension) =>
      _streamUrl('series', id, extension);

  String _streamUrl(String kind, int id, String extension) {
    final base = Uri.parse(credentials.apiBase);
    final user = Uri.encodeComponent(credentials.username);
    final password = Uri.encodeComponent(credentials.password);
    return '${base.scheme}://${base.authority}/$kind/$user/$password/$id.$extension';
  }

  // ---- Transport ----

  /// A category list and its items, one call each instead of one per category.
  Future<T> _fetchPair<T>(
    String categoriesAction,
    String itemsAction,
    T Function(String categories, String items) parse,
  ) async {
    // Future.wait, not record `.wait`: the latter wraps failures in a
    // ParallelWaitError and the user saw that instead of the real message.
    final bodies = await Future.wait([
      _fetch({'action': categoriesAction}),
      _fetch({'action': itemsAction}),
    ]);
    return _parseInBackground(parse, bodies[0], bodies[1]);
  }

  /// Static so the closure sent to the isolate can't capture this client.
  static Future<T> _parseInBackground<T>(
    T Function(String, String) parse,
    String first,
    String second,
  ) => Isolate.run(() => parse(first, second));

  Future<String> _fetch(Map<String, String> params) async {
    final uri = Uri.parse(credentials.apiBase).replace(
      queryParameters: {
        'username': credentials.username,
        'password': credentials.password,
        ...params,
      },
    );
    final userAgent = credentials.userAgent?.trim() ?? '';

    final Response<dynamic> response;
    try {
      response = await _dio.getUri<dynamic>(
        uri,
        options: Options(
          headers: {
            'Accept': 'application/json, text/plain, */*',
            'Accept-Language': 'tr,en-US;q=0.9,en;q=0.8',
            'User-Agent': userAgent.isEmpty ? _defaultUserAgent : userAgent,
            'Cache-Control': 'no-cache',
          },
        ),
      );
    } on DioException catch (e) {
      throw XtreamApiException(_connectionMessage(e), status: 503);
    }

    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw XtreamApiException(
        status == 401 || status == 403
            ? 'Sunucu girişi reddetti ($status). Bilgilerini kontrol et.'
            : 'Sunucu isteği başarısız oldu ($status).',
        status: status,
      );
    }
    return '${response.data ?? ''}';
  }
}

/// Dio's own messages contain the full URL, password included.
String _connectionMessage(DioException e) => switch (e.type) {
  DioExceptionType.connectionTimeout ||
  DioExceptionType.sendTimeout ||
  DioExceptionType.receiveTimeout => 'Sunucu zamanında yanıt vermedi.',
  DioExceptionType.badCertificate => 'Sunucunun güvenlik sertifikası geçersiz.',
  _ => 'Sunucuya bağlanılamadı. Adresi ve internet bağlantını kontrol et.',
};
