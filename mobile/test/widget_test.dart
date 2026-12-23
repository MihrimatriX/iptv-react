import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:iptv_flutter/core/storage/prefs_storage.dart';
import 'package:iptv_flutter/core/xtream/xtream_client.dart';
import 'package:iptv_flutter/features/auth/models/credentials.dart';
import 'package:iptv_flutter/features/auth/providers/auth_provider.dart';
import 'package:iptv_flutter/features/browse/widgets/channel_tile.dart';
import 'package:iptv_flutter/features/library/widgets/poster.dart';
import 'package:iptv_flutter/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _pumpApp(
  WidgetTester tester, {
  Map<String, Object> prefs = const {},
  Future<void> Function(IptvCredentials)? check,
  Size size = const Size(400, 860),
}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(prefs);
  final preferences = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        if (check != null) credentialCheckProvider.overrideWithValue(check),
      ],
      child: const IptvApp(),
    ),
  );
  await tester.pumpAndSettle();
  return preferences;
}

const _demo = {'iptv_demo_session': true};

Finder _nav(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is NavigationBar || w is NavigationRail),
  matching: find.text(label),
);

void main() {
  setUp(() {
    // The bundled fallback font is fine here; no downloads in tests.
    GoogleFonts.config.allowRuntimeFetching = false;
    final secure = <String, String>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async {
            final args = (call.arguments as Map?) ?? const {};
            switch (call.method) {
              case 'read':
                return secure[args['key']];
              case 'write':
                secure[args['key'] as String] = args['value'] as String;
              case 'delete':
                secure.remove(args['key']);
            }
            return null;
          },
        );
  });

  testWidgets('signs in, shows the panel error, fills in an M3U link', (
    tester,
  ) async {
    IptvCredentials? checked;
    await _pumpApp(
      tester,
      check: (credentials) async {
        checked = credentials;
        throw const XtreamApiException('Kullanıcı adı veya şifre hatalı.');
      },
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Sunucu adresi'),
      'http://panel.example:8080/get.php?username=ali&password=gizli&type=m3u',
    );
    await tester.pump();
    expect(find.text('http://panel.example:8080'), findsOneWidget);
    expect(find.text('ali'), findsOneWidget);

    // The keyboard's "go" key signs in too.
    await tester.showKeyboard(find.widgetWithText(TextFormField, 'Şifre'));
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(checked!.apiBase, 'http://panel.example:8080/player_api.php');
    expect(checked!.password, 'gizli');
    expect(find.text('Kullanıcı adı veya şifre hatalı.'), findsOneWidget);
  });

  testWidgets('demo: search, favourite and categories on live TV', (
    tester,
  ) async {
    await _pumpApp(tester, prefs: _demo);
    expect(find.text('Ulusal'), findsWidgets);

    await tester.enterText(find.byType(TextField), 'haberturk');
    await tester.pumpAndSettle();
    expect(find.byType(ChannelTile), findsOneWidget);
    await tester.tap(find.byTooltip('Favorilere ekle'));
    await tester.pumpAndSettle();

    await tester.tap(_nav('Favoriler'));
    await tester.pumpAndSettle();
    expect(find.text('Habertürk Demo'), findsWidgets);
  });

  testWidgets('demo: film page, favourite film, resume label', (tester) async {
    await _pumpApp(
      tester,
      prefs: {
        ..._demo,
        'iptv_resume': '{"movie:70001":{"p":125,"d":734,"at":1}}',
      },
    );
    await tester.tap(_nav('Filmler'));
    await tester.pumpAndSettle();
    expect(find.text('İzlemeye devam et'), findsOneWidget);

    await tester.tap(find.byType(PosterCard).first);
    await tester.pumpAndSettle();
    expect(find.text('Devam et · 2:05'), findsOneWidget);
    expect(find.byTooltip('Baştan başlat'), findsOneWidget);

    await tester.tap(find.byTooltip('Favorilere ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Geri'));
    await tester.pumpAndSettle();
    await tester.tap(_nav('Favoriler'));
    await tester.pumpAndSettle();
    expect(find.text('Gece Operasyonu'), findsWidgets);
  });

  testWidgets('demo: series page switches seasons', (tester) async {
    await _pumpApp(tester, prefs: _demo);
    await tester.tap(_nav('Diziler'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PosterCard).first);
    await tester.pumpAndSettle();
    expect(find.text('Oynat · S1 B1'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('2. Sezon'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('2. Sezon'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '2. Sezon'))
          .selected,
      isTrue,
    );
  });

  testWidgets('demo: signing out returns to the sign-in page', (tester) async {
    final prefs = await _pumpApp(tester, prefs: _demo);
    await tester.tap(_nav('Ayarlar'));
    await tester.pumpAndSettle();
    final signOut = find.text('Demodan çık');
    await tester.scrollUntilVisible(
      signOut,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(signOut.first);
    await tester.pumpAndSettle();
    expect(find.text('Sunucu adresi'), findsOneWidget);
    expect(prefs.getBool('iptv_demo_session'), isFalse);
  });

  // Overflows fail a widget test, so walking every tab is the check.
  for (final (name, size) in const [
    ('small phone', Size(320, 568)),
    ('landscape', Size(860, 400)),
    ('tablet', Size(1000, 1300)),
  ]) {
    testWidgets('every tab fits on a $name', (tester) async {
      await _pumpApp(tester, prefs: _demo, size: size);
      for (final tab in ['Filmler', 'Diziler', 'Favoriler', 'Ayarlar']) {
        await tester.tap(_nav(tab));
        await tester.pumpAndSettle();
      }
      await tester.tap(_nav('Diziler'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(PosterCard).first);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Geri'), findsOneWidget);
    });
  }
}
