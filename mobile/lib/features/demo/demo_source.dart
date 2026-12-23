import '../../core/media_source.dart';
import '../../core/xtream/xtream_models.dart';

// Public sample HLS streams (not IPTV content), so the app can be tried without
// an account. Mirrors packages/core/src/demo.ts.
const _liveUrls = [
  'https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8',
  'https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_4x3/bipbop_4x3_variant.m3u8',
  'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
  // Real 24/7 live test stream.
  'https://demo.unified-streaming.com/k8s/live/stable/live.isml/.m3u8',
  'https://demo.unified-streaming.com/k8s/features/stable/video/tears-of-steel/tears-of-steel.ism/.m3u8',
];

const _filmUrls = [
  'https://demo.unified-streaming.com/k8s/features/stable/video/tears-of-steel/tears-of-steel.ism/.m3u8',
  'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
];

const _channels = {
  'Ulusal': [
    'TRT 1 Demo', 'Kanal Demo', 'Show Demo', 'Star Demo', 'ATV Demo',
    'FOX Demo', 'TV8 Demo', 'NOW Demo', //
  ],
  'Haber': [
    'TRT Haber Demo', 'Habertürk Demo', 'CNN Türk Demo', 'NTV Demo',
    'A Haber Demo', 'Halk TV Demo', //
  ],
  'Spor': [
    'beIN Sports 1 Demo', 'beIN Sports 2 Demo', 'S Sport Demo',
    'TRT Spor Demo', 'A Spor Demo', 'Sportivo Demo', 'Futbol Arena Demo', //
  ],
  'Belgesel': [
    'National Geographic Demo', 'Discovery Demo', 'History Demo',
    'TRT Belgesel Demo', 'BBC Earth Demo', //
  ],
  'Çocuk': [
    'TRT Çocuk Demo', 'Cartoon Network Demo', 'Disney Channel Demo',
    'Minika GO Demo', 'Nick Jr. Demo', //
  ],
  'Müzik': [
    'Kral TV Demo', 'Power Türk Demo', 'Number1 Demo', 'Dream Türk Demo', //
  ],
  'Film & Dizi': [
    'Sinema Demo 1', 'Sinema Demo 2', 'Dizi Demo HD', 'Komedi Demo',
    'Aksiyon Demo', 'Klasikler Demo', //
  ],
};

const _movies = {
  'Aksiyon': [
    'Gece Operasyonu', 'Son Kurşun', 'Kırmızı Hat', 'Sınırda',
    'Kuzey Rüzgarı', 'Hedef 7', //
  ],
  'Bilim Kurgu': [
    'Çelik Gözyaşları', 'Yörünge', 'Kayıp Gezegen', 'Zaman Kapısı',
    'Mars 2099', //
  ],
  'Animasyon': ['Büyük Tavşan', 'Sintel', 'Küçük Kaşif', 'Ormanın Sesi'],
  'Belgesel': ['Derin Mavi', 'Buzulların Sırrı', "Anadolu'nun Kalbi"],
};

const _series = {
  'Yerli Diziler': [
    'Mahalle', 'Boğaz Işıkları', 'Eski Kasaba', 'Kayıp Mektuplar', //
  ],
  'Yabancı Diziler': ['Northern Line', 'The Archive', 'Signal', 'Harbor'],
};

const _episodeNames = [
  'Başlangıç', 'Eski Dostlar', 'Sır', 'Fırtına', 'Dönüş', 'Final', //
];

const _programmes = [
  ('Sabah Haberleri', 'Günün öne çıkan gelişmeleri, hava durumu ve trafik.'),
  ('Belgesel Kuşağı', 'Doğa, bilim ve tarih üzerine seçilmiş belgeseller.'),
  ('Öğle Bülteni', 'Yurttan ve dünyadan son dakika haberleri.'),
  ('Yemek Atölyesi', 'Mevsim sebzeleriyle pratik tarifler.'),
  ('Spor Masası', 'Haftanın maçları, transfer gündemi ve yorumlar.'),
  ('Akşam Ana Haber', 'Günün özeti ve canlı bağlantılar.'),
  ('Prime Time Dizi', 'Sevilen dizinin yeni bölümü.'),
  ('Gece Sineması', 'Ödüllü yapımlardan seçkiler.'),
  ('Müzik Listesi', 'Haftanın en çok dinlenen klipleri.'),
];

class DemoSource implements MediaSource {
  @override
  String? get cacheKey => null;

  @override
  Future<AccountInfo?> account() async => null;

  @override
  Future<List<ChannelCategory>> liveCatalog() async {
    var id = 90001;
    var number = 1;
    return [
      for (final MapEntry(key: category, value: names) in _channels.entries)
        ChannelCategory(
          id: 'demo-$category',
          name: category,
          streams: [
            for (final name in names)
              ChannelStream(
                id: id,
                name: name,
                number: number++,
                categoryId: 'demo-$category',
                // No logo: the avatar draws a monogram.
                demoUrl: _liveUrls[id++ % _liveUrls.length],
              ),
          ],
        ),
    ];
  }

  @override
  Future<List<EpgEntry>> shortEpg(ChannelStream channel) async =>
      demoEpg(channel.id, DateTime.now());

  @override
  Future<List<MediaCategory<VodItem>>> movies() async {
    var id = 70001;
    return [
      for (final MapEntry(key: category, value: names) in _movies.entries)
        MediaCategory(
          id: 'demo-$category',
          name: category,
          items: [
            for (final name in names)
              VodItem(
                id: id,
                name: name,
                categoryId: 'demo-$category',
                rating: 5 + ((id++ * 7) % 45) / 10,
                extension: 'm3u8',
              ),
          ],
        ),
    ];
  }

  @override
  Future<List<MediaCategory<SeriesItem>>> series() async {
    var id = 80001;
    return [
      for (final MapEntry(key: category, value: names) in _series.entries)
        MediaCategory(
          id: 'demo-$category',
          name: category,
          items: [
            for (final name in names)
              SeriesItem(
                id: id,
                name: name,
                categoryId: 'demo-$category',
                rating: 6 + ((id++ * 3) % 35) / 10,
                genre: 'Dram',
                releaseDate: '2023',
              ),
          ],
        ),
    ];
  }

  @override
  Future<MediaDetails> details(MediaItem item) async => switch (item) {
    VodItem() => MediaDetails(
      title: item.name,
      plot: 'Bu bir demo içeriktir. Gerçek film bilgileri Xtream panelinden gelir: özet, oyuncular, yönetmen ve süre.',
      cast: 'Demo Oyuncu, Örnek Oyuncu',
      director: 'Demo Yönetmen',
      genre: item.categoryId.replaceFirst('demo-', ''),
      releaseDate: '2024',
      duration: const Duration(seconds: 734),
      rating: item.rating,
    ),
    SeriesItem() => MediaDetails(
      title: item.name,
      plot:
          'Bu bir demo dizidir. Sezonlar ve bölümler Xtream panelinden gelir.',
      cast: 'Demo Oyuncu, Örnek Oyuncu',
      director: 'Demo Yönetmen',
      genre: item.genre,
      releaseDate: item.releaseDate,
      rating: item.rating,
      seasons: [
        for (final (season, count) in const [(1, 6), (2, 4)])
          Season(
            number: season,
            name: '$season. Sezon',
            episodes: [
              for (var i = 1; i <= count; i++)
                Episode(
                  id: item.id * 100 + season * 10 + i,
                  title: _episodeNames[(i - 1) % _episodeNames.length],
                  season: season,
                  number: i,
                  extension: 'm3u8',
                  plot: 'Demo bölüm açıklaması.',
                  duration: const Duration(seconds: 734),
                ),
            ],
          ),
      ],
    ),
  };

  @override
  String liveUrl(ChannelStream channel) => channel.demoUrl ?? _liveUrls.first;

  @override
  String movieUrl(VodItem item, MediaDetails? details) =>
      _filmUrls[item.id % _filmUrls.length];

  @override
  String episodeUrl(Episode episode) =>
      _filmUrls[episode.id % _filmUrls.length];
}

/// Deterministic half-hour and hour slots around [now].
List<EpgEntry> demoEpg(int channelId, DateTime now, {int count = 8}) {
  const slot = Duration(minutes: 30);
  var start = DateTime.fromMillisecondsSinceEpoch(
    now.millisecondsSinceEpoch ~/ slot.inMilliseconds * slot.inMilliseconds,
  ).subtract(slot);
  return [
    for (var i = 0; i < count; i++)
      () {
        final (title, text) = _programmes[(channelId + i) % _programmes.length];
        final end = start.add((channelId + i) % 3 == 0 ? slot * 2 : slot);
        final entry = EpgEntry(
          title: title,
          description: text,
          start: start,
          end: end,
        );
        start = end;
        return entry;
      }(),
  ];
}
