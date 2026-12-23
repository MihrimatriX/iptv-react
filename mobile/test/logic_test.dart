import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_flutter/core/format.dart';
import 'package:iptv_flutter/core/search.dart';
import 'package:iptv_flutter/core/storage/catalog_cache.dart';
import 'package:iptv_flutter/core/storage/prefs_storage.dart';
import 'package:iptv_flutter/core/xtream/xtream_models.dart';
import 'package:iptv_flutter/features/demo/demo_source.dart';
import 'package:iptv_flutter/features/library/providers/library_provider.dart';
import 'package:iptv_flutter/features/player/play_queue.dart';
import 'package:iptv_flutter/features/player/playback_policy.dart';
import 'package:iptv_flutter/features/player/widgets/player_sheets.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('foldForSearch is Turkish- and separator-tolerant', () {
    bool matches(String name, String q) =>
        foldForSearch(name).contains(foldForSearch(q));
    expect(matches('Habertürk Demo', 'haberturk'), isTrue);
    expect(matches('İzmir TV', 'izmir'), isTrue);
    expect(matches('ISTANBUL', 'istanbul'), isTrue);
    expect(matches('Çocuk Kanalı', 'COCUK KANALI'), isTrue);
    expect(matches('TR | TRT 1 HD', 'trt1'), isTrue);
    expect(matches('TV8 Demo', 'tv 8'), isTrue);
    expect(matches('NTV Demo', 'trt'), isFalse);
  });

  test('names sort in Turkish alphabetical order', () {
    final names = [
      'Zeka',
      'Çocuk',
      'Cz',
      'İzmir',
      'Isparta',
      'Dizi',
      'şov',
      'Spor',
    ];
    sortByName(names, (name) => name);
    expect(names, [
      'Cz', 'Çocuk', 'Dizi', 'Isparta', 'İzmir', 'Spor', 'şov', 'Zeka', //
    ]);
  });

  test('numbers in names sort by value', () {
    final names = ['TRT 10', 'TRT 2', 'TRT 1 HD', 'Bölüm 100', 'Bölüm 9'];
    sortByName(names, (name) => name);
    expect(names, ['Bölüm 9', 'Bölüm 100', 'TRT 1 HD', 'TRT 2', 'TRT 10']);
  });

  test('formatting', () {
    expect(formatPosition(const Duration(seconds: 125)), '2:05');
    expect(formatPosition(const Duration(seconds: 3725)), '1:02:05');
    expect(formatRuntime(const Duration(seconds: 6130)), '1 sa 42 dk');
    expect(formatRuntime(Duration.zero), isNull);
    expect(yearOf('14 Mart 2021'), '2021');
    expect(yearOf(''), isNull);
    expect(trackLabel('2', 'Commentary', 'eng'), 'İngilizce · Commentary');
    expect(trackLabel('2', null, 'und'), 'Parça 2');
  });

  group('playback policy', () {
    test('live backs off five times, a film gives up sooner', () {
      expect(reconnectDelay(0), const Duration(seconds: 1));
      expect(reconnectDelay(4), const Duration(seconds: 10));
      expect(reconnectDelay(5), isNull);
      expect(reconnectDelay(1, live: false), isNotNull);
      expect(reconnectDelay(2, live: false), isNull);
    });

    test('a channel gets longer to start than to stall', () {
      final stall = stallTimeout(live: true);
      expect(stallTimeout(live: true, opening: true), greaterThan(stall));
      expect(stallTimeout(live: false), greaterThan(stall));
    });

    test('only a refused stream counts as an open failure', () {
      expect(isOpenFailure('Failed to open http://host/movie/1.mp4.'), isTrue);
      expect(isOpenFailure('Failed to recognize file format.'), isTrue);
      expect(isOpenFailure('tcp: Failed to resolve hostname host'), isFalse);
      expect(isOpenFailure('Could not open codec.'), isFalse);
    });

    test('an early end is a dropped connection, not the end', () {
      const film = Duration(minutes: 100);
      expect(isFinished(const Duration(minutes: 40), film), isFalse);
      expect(isFinished(const Duration(minutes: 99), film), isTrue);
      expect(isFinished(Duration.zero, Duration.zero), isFalse);
    });
  });

  group('play queue', () {
    final source = DemoSource();

    test('channels go round', () async {
      final channels = (await source.liveCatalog()).first.streams;
      final queue = PlayQueue.live(source, channels, channels.last);
      expect(queue.index, channels.length - 1);
      expect(queue.step(queue.index, 1), 0);
      expect(queue.step(0, -1), channels.length - 1);
      expect(queue.itemAt(0).isLive, isTrue);
    });

    test('episodes run into the next season and stop at the end', () async {
      final series = (await source.series()).first.items.first;
      final seasons = (await source.details(series)).seasons;
      final queue = PlayQueue.episodes(
        source,
        series,
        seasons,
        seasons[0].episodes.last,
      );
      final next = queue.step(queue.index, 1)!;
      expect(queue.itemAt(next).subtitle, startsWith('S2 B1'));
      expect(queue.itemAt(next).seriesId, series.id);
      expect(queue.step(queue.length - 1, 1), isNull);
      expect(queue.step(0, -1), isNull);
    });
  });

  group('resume', () {
    late ProviderContainer container;
    const film = Duration(minutes: 90);

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      container = ProviderContainer.test(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
    });

    test(
      'keeps a position, ignores the opening, forgets the credits',
      () async {
        final resume = container.read(resumeProvider.notifier);
        await resume.save('movie:1', const Duration(seconds: 10), film);
        expect(container.read(resumeProvider), isEmpty);

        await resume.save('movie:1', const Duration(minutes: 45), film);
        expect(container.read(resumeProvider)['movie:1']!.progress, 0.5);
        // …and it is on disk.
        final saved = container.read(settingsRepositoryProvider).readResume();
        expect(saved['movie:1']!.position, const Duration(minutes: 45));

        await resume.save(
          'movie:1',
          const Duration(seconds: 89 * 60 + 30),
          film,
        );
        expect(container.read(resumeProvider), isEmpty);
      },
    );

    test('drops the oldest beyond 200 titles', () async {
      final resume = container.read(resumeProvider.notifier);
      final settings = container.read(settingsRepositoryProvider);
      await settings.writeResume({
        for (var i = 0; i < 200; i++)
          'movie:$i': ResumeEntry(
            position: const Duration(minutes: 5),
            duration: film,
            savedAt: DateTime(2026, 1, 1).add(Duration(minutes: i)),
          ),
      });
      container.invalidate(resumeProvider);
      await resume.save('movie:999', const Duration(minutes: 5), film);
      final entries = container.read(resumeProvider);
      expect(entries, hasLength(200));
      expect(entries, isNot(contains('movie:0')));
      expect(entries, contains('movie:999'));
    });
  });

  test('catalog cache: round trip, per account, broken file', () async {
    final directory = await Directory.systemTemp.createTemp('iptv_cache_test');
    addTearDown(() => directory.delete(recursive: true));
    final cache = CatalogCache(directory: () async => directory);
    expect(await cache.read('a'), isNull);

    await cache.write('a', const [
      ChannelCategory(
        id: '1',
        name: 'Haber',
        streams: [ChannelStream(id: 7, name: 'NTV', number: 3)],
      ),
    ]);
    final restored = (await cache.read('a'))!.categories.single;
    expect((restored.name, restored.streams.single.number), ('Haber', 3));
    expect(await cache.read('b'), isNull);

    File('${directory.path}/live_catalog.json').writeAsStringSync('{"acc');
    expect(await cache.read('a'), isNull);

    await cache.clear();
    await cache.clear(); // already gone: no error
  });

  test('the 1.0 catalog with passwords in it is removed', () async {
    SharedPreferences.setMockInitialValues({
      'iptv_catalog_cache_payload': 'http://h/live/u/secret/1.m3u8',
      'iptv_catalog_cache_at': 1,
      'iptv_favorite_stream_ids': ['4', 'x'],
    });
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsRepository(prefs);
    await settings.removeLegacyCatalog();
    expect(prefs.getKeys(), {'iptv_favorite_stream_ids'});
    expect(settings.readFavoriteChannels(), {4});
  });
}
