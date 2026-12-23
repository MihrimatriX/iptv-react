# AFU IPTV Player (Flutter)

The phone and tablet app of this repository, for Android and iOS. It talks to your
Xtream Codes panel directly, so it doesn't need the Next.js server.

Display name **AFU IPTV Player**, application id `com.mihrimatrix.iptv_flutter`.

## Features

- Sign in with server address, username and password, or paste an M3U
  `get.php?username=…&password=…` link into the address field. The account is
  checked before it is saved. A demo mode needs no account.
- Live TV: categories, channel numbers, recently watched, now/next and the
  programme guide in the player. Swipe up or down to change channel.
- Films and series: posters, detail pages, seasons and episodes, "continue
  watching", resume where you left off, next episode starts on its own.
- Player (`media_kit`): full screen, seek bar, ±10 s (buttons or double tap at the
  sides), audio tracks, subtitles, playback speed. Reconnects on its own when a
  stream drops, and shows an error with "Tekrar dene" when that doesn't help.
- Search that ignores case, spacing and Turkish characters ("trt1" finds
  "TR | TRT 1 HD"); favourites for channels, films and series.
- Settings: account status, expiry and connections, theme, keep the screen on,
  reload the lists.

## Requirements

- Flutter 3.50 or newer
- Android: SDK 36, JDK 17. Runs on Android 7.0 (API 24) and later.
- iOS: Xcode and CocoaPods on a Mac

## Develop

```bash
cd mobile
flutter pub get
flutter run
flutter analyze
flutter test
```

In the Android emulator the picture can stay black while the sound plays: its
graphics driver refuses the OpenGL context mpv asks for. A second stream in the
same player (next channel, next episode, reconnect) then doesn't start at all.
Test video on a phone.

## Build the APKs

```bash
flutter build apk --release --split-per-abi
# build/app/outputs/flutter-apk/app-arm64-v8a-release.apk is the one for current phones
```

Android only installs an update that is signed with the same key as the installed
app. Without a key of your own, Flutter signs with the debug key of the computer
that built the APK, so an APK built elsewhere can't replace it. Create a key once
and **keep a backup**, because losing it means every user has to reinstall:

```bash
keytool -genkeypair -v -keystore android/release.jks -alias iptv \
  -keyalg RSA -keysize 4096 -validity 10000
```

Then create `android/key.properties` (both files are gitignored):

```properties
storeFile=release.jks
storePassword=<password>
keyAlias=iptv
keyPassword=<password>
```

CI (`.github/workflows/mobile.yml`) signs with the same key when these repository
secrets exist: `ANDROID_KEYSTORE_BASE64` (`base64 -w0 android/release.jks`),
`ANDROID_KEYSTORE_PASSWORD` and `ANDROID_KEY_ALIAS`.

## Structure

```
lib/
  core/           Xtream client and parser, media source, storage, theme, router
  features/
    auth/         sign-in, stored account
    browse/       tabs, live TV, favourites
    library/      films and series: lists, detail pages, resume positions
    player/       play queue, retry policy, player, sheets
    settings/     account, theme, lists, sign-out
    demo/         sample catalog with public test streams
```

`core/xtream` mirrors `packages/core`, which the web, TV and desktop apps share,
and `test/xtream_test.dart` repeats its test cases.

## What is stored on the device

| Data | Where |
| --- | --- |
| Server, username, password | Android Keystore / iOS Keychain (`flutter_secure_storage`) |
| Channel list, five minutes | App cache folder, without passwords |
| Favourites, resume positions, theme, last category | `shared_preferences` |

`flutter_secure_storage` stays on version 10 on purpose. It moves the accounts
saved by app version 1.0 to the new format; version 11 can't read them any more.

The app does not provide any content. Use it with an IPTV subscription you are
allowed to use.
