/// Panel JSON → models. Pure and top-level so it runs in an isolate and is
/// unit-tested without a network. Panels differ a lot: almost every field is
/// optional and numbers often arrive as strings. Mirrors packages/core/src.
library;

import 'dart:convert';

import '../search.dart';
import 'xtream_models.dart';

class XtreamApiException implements Exception {
  const XtreamApiException(this.message, {this.status});

  final String message;
  final int? status;

  @override
  String toString() => message;
}

// ---- Field helpers ----

String _str(Object? value) => value == null ? '' : '$value'.trim();

String? _text(Object? value) {
  final text = _str(value);
  return text.isEmpty ? null : text;
}

String? _firstText(List<Object?> values) {
  for (final value in values) {
    final text = _text(value);
    if (text != null) return text;
  }
  return null;
}

double? _num(Object? value) => double.tryParse(_str(value));

int? _int(Object? value) {
  final number = _num(value);
  return number != null && number.isFinite ? number.toInt() : null;
}

/// First usable http(s) image in a string or a list of them.
String? _image(Object? value) {
  final candidate = value is List
      ? value.firstWhere((v) => _str(v).isNotEmpty, orElse: () => null)
      : value;
  final url = _str(candidate);
  return RegExp(r'^https?://', caseSensitive: false).hasMatch(url) ? url : null;
}

String _extension(Object? value) {
  final text = _str(value).replaceFirst(RegExp(r'^\.'), '');
  return text.isEmpty ? 'mp4' : text;
}

/// "rating" is usually 0–10; "rating_5based" is the five-star scale.
double? _rating(Object? ten, [Object? five]) {
  final tenBased = _num(ten);
  if (tenBased != null && tenBased > 0) return tenBased.clamp(0, 10).toDouble();
  final fiveBased = _num(five);
  if (fiveBased == null || fiveBased <= 0) return null;
  return (fiveBased * 2).clamp(0, 10).toDouble();
}

Duration? _duration(Object? seconds, Object? hms) {
  final value = _num(seconds);
  if (value != null && value > 0) return Duration(seconds: value.toInt());
  final match = RegExp(r'^(\d+):(\d{2}):(\d{2})$').firstMatch(_str(hms));
  if (match == null) return null;
  return Duration(
    hours: int.parse(match[1]!),
    minutes: int.parse(match[2]!),
    seconds: int.parse(match[3]!),
  );
}

Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};

// ---- Bodies ----

Object? decodeBody(String body) {
  try {
    return jsonDecode(body);
  } on FormatException {
    throw const XtreamApiException(
      'Sunucu beklenmedik bir yanıt döndürdü.',
      status: 502,
    );
  }
}

/// Lists come back as `{user_info: {auth: 0}}` instead of `[]` on bad
/// credentials, and as `null` for an empty category.
List<Map<String, dynamic>> _list(String body) {
  final raw = decodeBody(body);
  if (raw is List) return raw.whereType<Map>().map(_map).toList();
  if (raw is Map && raw.containsKey('user_info')) {
    throw const XtreamApiException(
      'Kimlik doğrulama başarısız. Sunucu adresi, kullanıcı adı ve şifreyi kontrol edin.',
      status: 401,
    );
  }
  return const [];
}

AccountInfo parseAccount(String body) {
  final user = _map(_map(decodeBody(body))['user_info']);
  if (_int(user['auth']) != 1) {
    throw const XtreamApiException(
      'Kullanıcı adı veya şifre hatalı.',
      status: 401,
    );
  }
  final expires = _int(user['exp_date']);
  return AccountInfo(
    username: _str(user['username']),
    status: _text(user['status']) ?? 'Active',
    expiresAt: expires == null || expires <= 0
        ? null
        : DateTime.fromMillisecondsSinceEpoch(expires * 1000),
    isTrial: _str(user['is_trial']) == '1',
    activeConnections: _int(user['active_cons']),
    maxConnections: _int(user['max_connections']),
  );
}

/// Groups channels under their categories, drops empty categories and sorts.
List<ChannelCategory> parseLiveCatalog(String categories, String streams) {
  final byCategory = <String, List<ChannelStream>>{};
  // Categories first: a 401 there is the clearer error.
  final rawCategories = _list(categories);
  for (final raw in _list(streams)) {
    final id = _int(raw['stream_id']);
    if (id == null) continue;
    final categoryId = _str(raw['category_id']);
    byCategory
        .putIfAbsent(categoryId, () => [])
        .add(
          ChannelStream(
            id: id,
            name: _str(raw['name']),
            icon: _image(raw['stream_icon']),
            number: _int(raw['num']),
            categoryId: categoryId,
          ),
        );
  }
  for (final channels in byCategory.values) {
    sortByName(channels, (channel) => channel.name);
  }
  final catalog = [
    for (final raw in rawCategories)
      if (byCategory[_str(raw['category_id'])] case final channels?)
        ChannelCategory(
          id: _str(raw['category_id']),
          name: _str(raw['category_name']),
          streams: channels,
        ),
  ];
  sortByName(catalog, (category) => category.name);
  return catalog;
}

/// Keeps the panel's order inside a category: most put new titles first.
List<MediaCategory<T>> _groupMedia<T extends MediaItem>(
  List<Map<String, dynamic>> categories,
  Iterable<T> items,
) {
  final byCategory = <String, List<T>>{};
  for (final item in items) {
    byCategory.putIfAbsent(item.categoryId, () => []).add(item);
  }
  return [
    for (final raw in categories)
      if (byCategory[_str(raw['category_id'])] case final group?)
        MediaCategory(
          id: _str(raw['category_id']),
          name: _str(raw['category_name']),
          items: group,
        ),
  ];
}

List<MediaCategory<VodItem>> parseMovies(String categories, String streams) {
  final rawCategories = _list(categories);
  return _groupMedia(rawCategories, [
    for (final raw in _list(streams))
      if (_int(raw['stream_id']) case final id?)
        VodItem(
          id: id,
          name: _str(raw['name']),
          categoryId: _str(raw['category_id']),
          poster: _image(raw['stream_icon']),
          rating: _rating(raw['rating'], raw['rating_5based']),
          extension: _extension(raw['container_extension']),
        ),
  ]);
}

List<MediaCategory<SeriesItem>> parseSeries(String categories, String series) {
  final rawCategories = _list(categories);
  return _groupMedia(rawCategories, [
    for (final raw in _list(series))
      if (_int(raw['series_id']) case final id?)
        SeriesItem(
          id: id,
          name: _str(raw['name']),
          categoryId: _str(raw['category_id']),
          poster: _image(raw['cover']),
          rating: _rating(raw['rating'], raw['rating_5based']),
          plot: _text(raw['plot']),
          genre: _text(raw['genre']),
          releaseDate: _firstText([raw['releaseDate'], raw['release_date']]),
        ),
  ]);
}

MediaDetails parseMovieDetails(String body) {
  final data = _map(decodeBody(body));
  final info = _map(data['info']); // some panels send [] when there is none
  final movie = _map(data['movie_data']);
  return MediaDetails(
    title: _firstText([info['name'], movie['name'], info['o_name']]),
    plot: _firstText([info['plot'], info['description']]),
    cast: _firstText([info['cast'], info['actors']]),
    director: _text(info['director']),
    genre: _text(info['genre']),
    releaseDate: _firstText([info['releasedate'], info['release_date']]),
    duration: _duration(info['duration_secs'], info['duration']),
    rating: _rating(info['rating']),
    poster: _image(info['movie_image']) ?? _image(info['cover_big']),
    backdrop: _image(info['backdrop_path']),
    extension: _text(movie['container_extension']) == null
        ? null
        : _extension(movie['container_extension']),
  );
}

MediaDetails parseSeriesDetails(String body) {
  final data = _map(decodeBody(body));
  final info = _map(data['info']);

  // Keyed by season number on most panels, a flat list on a few.
  final rawEpisodes = <Map<String, dynamic>>[];
  switch (data['episodes']) {
    case final List<dynamic> flat:
      for (final entry in flat) {
        // …and a list of lists on a few others.
        rawEpisodes.addAll(entry is List ? entry.map(_map) : [_map(entry)]);
      }
    case final Map<dynamic, dynamic> keyed:
      keyed.forEach((season, list) {
        if (list is! List) return;
        for (final entry in list) {
          rawEpisodes.add({'season': season, ..._map(entry)});
        }
      });
  }

  final names = <int, String>{};
  if (data['seasons'] case final List<dynamic> seasons) {
    for (final raw in seasons.map(_map)) {
      final name = _text(raw['name']);
      if (name != null) names[_int(raw['season_number']) ?? 0] = name;
    }
  }

  final bySeason = <int, List<Episode>>{};
  for (final raw in rawEpisodes) {
    final id = _int(raw['id']);
    if (id == null) continue;
    final season = _int(raw['season']) ?? 1;
    final epInfo = _map(raw['info']);
    bySeason
        .putIfAbsent(season, () => [])
        .add(
          Episode(
            id: id,
            title: _str(raw['title']),
            season: season,
            number: _int(raw['episode_num']) ?? 0,
            extension: _extension(raw['container_extension']),
            plot: _text(epInfo['plot']),
            duration: _duration(epInfo['duration_secs'], epInfo['duration']),
            still: _image(epInfo['movie_image']),
          ),
        );
  }

  return MediaDetails(
    title: _text(info['name']),
    plot: _text(info['plot']),
    cast: _text(info['cast']),
    director: _text(info['director']),
    genre: _text(info['genre']),
    releaseDate: _firstText([info['releaseDate'], info['release_date']]),
    rating: _rating(info['rating'], info['rating_5based']),
    poster: _image(info['cover']),
    backdrop: _image(info['backdrop_path']),
    seasons: [
      for (final number in bySeason.keys.toList()..sort())
        Season(
          number: number,
          name: names[number] ?? '$number. Sezon',
          episodes: bySeason[number]!
            ..sort((a, b) => a.number.compareTo(b.number)),
        ),
    ],
  );
}

/// EPG titles and descriptions are base64 UTF-8; a few panels send plain text.
String _decodeEpgText(Object? value) {
  final text = _str(value);
  if (text.isEmpty) return '';
  try {
    return utf8.decode(base64.decode(base64.normalize(text))).trim();
  } on FormatException {
    return text;
  }
}

DateTime? _epgTime(Object? timestamp, Object? fallback) {
  final seconds = _int(timestamp);
  if (seconds != null && seconds > 0) {
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  }
  // "2026-11-27 20:00:00": panel time with no zone; UTC is the least-bad guess.
  return DateTime.tryParse('${_str(fallback).replaceFirst(' ', 'T')}Z')
      ?.toLocal();
}

List<EpgEntry> parseEpg(String body) {
  final listings = _map(decodeBody(body))['epg_listings'];
  if (listings is! List) return const [];
  final entries = <EpgEntry>[];
  for (final raw in listings.map(_map)) {
    final start = _epgTime(raw['start_timestamp'], raw['start']);
    final end = _epgTime(raw['stop_timestamp'], raw['end']);
    if (start == null || end == null || !end.isAfter(start)) continue;
    entries.add(
      EpgEntry(
        title: _decodeEpgText(raw['title']),
        description: _decodeEpgText(raw['description']),
        start: start,
        end: end,
      ),
    );
  }
  return entries..sort((a, b) => a.start.compareTo(b.start));
}
