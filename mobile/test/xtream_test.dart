import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_flutter/core/xtream/normalize_api_base.dart';
import 'package:iptv_flutter/core/xtream/xtream_client.dart';
import 'package:iptv_flutter/core/xtream/xtream_parser.dart';
import 'package:iptv_flutter/features/auth/models/credentials.dart';

// Same cases as packages/core/src/xtream.test.ts, so both clients read a panel
// the same way.

String _b64(String text) => base64.encode(utf8.encode(text));

void main() {
  test('normalizeXtreamApiBase adds the endpoint and a scheme', () {
    expect(
      normalizeXtreamApiBase('http://h:8080/'),
      'http://h:8080/player_api.php',
    );
    expect(
      normalizeXtreamApiBase('panel.example:8080'),
      'http://panel.example:8080/player_api.php',
    );
    expect(
      normalizeXtreamApiBase('https://h/x/player_api.php?a=1'),
      'https://h/x/player_api.php',
    );
    expect(() => normalizeXtreamApiBase('  '), throwsFormatException);
  });

  test('parseM3uLink splits a link and ignores a plain address', () {
    expect(
      parseM3uLink(
        'http://h:8080/get.php?username=a%40b&password=p%26w&type=m3u_plus',
      ),
      (server: 'http://h:8080', username: 'a@b', password: 'p&w'),
    );
    expect(parseM3uLink('http://h:8080'), isNull);
    expect(parseM3uLink('http://h/get.php?username=a&password='), isNull);
  });

  test('builds stream URLs off the panel origin', () {
    final client = XtreamClient(
      const IptvCredentials(
        apiBase: 'http://panel.example:8080',
        username: 'user',
        password: 'p@ss/1',
      ),
    );
    const base = 'http://panel.example:8080';
    expect(client.liveUrl(5), '$base/live/user/p%40ss%2F1/5.m3u8');
    expect(client.movieUrl(9, 'mkv'), '$base/movie/user/p%40ss%2F1/9.mkv');
    expect(client.episodeUrl(3, 'mp4'), '$base/series/user/p%40ss%2F1/3.mp4');
  });

  test('parseLiveCatalog groups, drops empty categories and sorts', () {
    final catalog = parseLiveCatalog(
      jsonEncode([
        {'category_id': '2', 'category_name': 'Spor'},
        {'category_id': '1', 'category_name': 'Haber'},
        {'category_id': '3', 'category_name': 'Boş'},
      ]),
      jsonEncode([
        {'num': 2, 'name': 'Spor 2', 'stream_id': 20, 'category_id': '2'},
        {'num': '1', 'name': 'Haber 1', 'stream_id': '10', 'category_id': '1'},
        {
          'name': 'A Spor',
          'stream_id': 21,
          'category_id': 2,
          'stream_icon': 'not-a-url',
        },
        {'name': 'no id', 'category_id': '2'},
      ]),
    );
    expect(catalog.map((c) => c.name), ['Haber', 'Spor']);
    expect(catalog[1].streams.map((s) => s.name), ['A Spor', 'Spor 2']);
    expect(catalog[1].streams.first.icon, isNull);
    expect(catalog[0].streams.single.number, 1);
  });

  test('lists turn an auth failure into a 401 and HTML into a 502', () {
    Matcher fails(int status) => throwsA(
      isA<XtreamApiException>().having((e) => e.status, 'status', status),
    );
    expect(() => parseMovies('{"user_info":{"auth":0}}', '[]'), fails(401));
    expect(() => parseLiveCatalog('<html>', '[]'), fails(502));
    expect(() => parseAccount('{"user_info":{"auth":0}}'), fails(401));
    // An empty library is not an error.
    expect(parseSeries('null', '[]'), isEmpty);
  });

  test('parseAccount reads expiry and connections', () {
    final account = parseAccount(
      jsonEncode({
        'user_info': {
          'auth': 1,
          'username': 'user',
          'status': 'Active',
          'exp_date': '1893456000',
          'active_cons': '1',
          'max_connections': '2',
        },
      }),
    );
    expect(account.expiresAt!.millisecondsSinceEpoch, 1893456000 * 1000);
    expect((account.activeConnections, account.maxConnections), (1, 2));

    final unlimited = parseAccount(
      '{"user_info":{"auth":"1","username":"u","exp_date":null}}',
    );
    expect(unlimited.expiresAt, isNull);
  });

  test('films: list and details normalise panel quirks', () {
    final movie = parseMovies(
      '[{"category_id":"4","category_name":"Yeni"}]',
      jsonEncode([
        {
          'stream_id': '7',
          'name': 'Film',
          'category_id': '4',
          'stream_icon': 'http://img/p.jpg',
          'rating': '',
          'rating_5based': 4,
          'container_extension': 'mkv',
        },
      ]),
    ).single.items.single;
    expect((movie.id, movie.rating, movie.extension), (7, 8.0, 'mkv'));

    final details = parseMovieDetails(
      jsonEncode({
        'info': {
          'name': 'Film',
          'backdrop_path': ['https://img/b.jpg'],
          'duration': '01:42:10',
          'rating': '7.5',
        },
        'movie_data': {'stream_id': 7, 'container_extension': 'mkv'},
      }),
    );
    expect(details.duration, const Duration(seconds: 6130));
    expect(details.backdrop, 'https://img/b.jpg');
    expect((details.rating, details.extension), (7.5, 'mkv'));

    final bare = parseMovieDetails('{"info":[],"movie_data":{"name":"X"}}');
    expect(bare.title, 'X');
    // Null leaves the extension from the list in charge.
    expect(bare.extension, isNull);
  });

  test('series: episodes keyed by season, flat, or a list of lists', () {
    final keyed = parseSeriesDetails(
      jsonEncode({
        'seasons': [
          {'season_number': 1, 'name': 'Sezon 1'},
          {'season_number': 3, 'name': 'Boş'},
        ],
        'info': {'name': 'Dizi', 'rating_5based': 3},
        'episodes': {
          '1': [
            {
              'id': '102',
              'episode_num': 2,
              'title': 'B',
              'info': {'duration_secs': 1500},
            },
            {'id': '101', 'episode_num': 1, 'title': 'A', 'info': []},
          ],
          '2': [
            {'id': '201', 'episode_num': 1, 'title': 'C'},
          ],
        },
      }),
    );
    expect(keyed.seasons.map((s) => s.name), ['Sezon 1', '2. Sezon']);
    expect(keyed.seasons[0].episodes.map((e) => e.title), ['A', 'B']);
    expect(keyed.seasons[0].episodes[1].duration, const Duration(minutes: 25));
    expect(keyed.rating, 6);

    const episode = '{"id":5,"episode_num":1,"season":1,"title":"Tek"}';
    for (final episodes in ['[$episode]', '[[$episode]]']) {
      final details = parseSeriesDetails('{"episodes":$episodes}');
      expect(details.seasons.single.episodes.single.id, 5);
    }
  });

  test('EPG: base64 and plain titles, bad rows, now and progress', () {
    final epg = parseEpg(
      jsonEncode({
        'epg_listings': [
          {
            'title': _b64('Akşam Haberleri'),
            'description': _b64('Gündem'),
            'start_timestamp': '2000',
            'stop_timestamp': '3000',
          },
          {
            'title': _b64('Öğle'),
            'start_timestamp': '1000',
            'stop_timestamp': '2000',
          },
          {
            'title': 'düz metin',
            'start_timestamp': '5000',
            'stop_timestamp': '4000',
          },
        ],
      }),
    );
    expect(epg.map((e) => e.title), ['Öğle', 'Akşam Haberleri']);
    final at = DateTime.fromMillisecondsSinceEpoch(1500 * 1000);
    expect(epg.map((e) => e.isOnAir(at)), [true, false]);
    expect(epg.first.progress(at), 0.5);

    final fallback = parseEpg(
      jsonEncode({
        'epg_listings': [
          {
            'title': 'Düz başlık!',
            'start': '2026-01-01 10:00:00',
            'end': '2026-01-01 11:00:00',
          },
        ],
      }),
    ).single;
    expect(fallback.title, 'Düz başlık!');
    expect(fallback.start.toUtc(), DateTime.utc(2026, 1, 1, 10));
  });
}
