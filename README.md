# Subul app (Flutter)

The Android / iOS client for the Subul backend (`../subul-backend`), built from the design canvas
"Subul — App Screens": Arabic, right to left, three tabs (الأبواب · اقتراحاتي · حسابي).

```
lib/
  main.dart                     starts the app: session, API clients, Arabic locale, theme
  app/        app_scope.dart    hands api/admin/session to every screen (no state package)
              theme.dart        colors (a light and a dark palette, `context.colors`) and fonts of the design
              appearance.dart   light / dark / the phone's setting: saved choice, home sun/moon button,
                                Account › المظهر (الإعداد التلقائي للنظام · فاتح · داكن)
              home_shell.dart   the three tabs; opens what a tapped reminder asks for; admin badge
              length_bands.dart the minutes behind قصير / متوسط / طويل, read from the server at start
              link_sites.dart   which sites go in رابط الفيديو and which in الرابط السمعي, read from the server at start
  notifications/                the phone reminders (daily clip, suggest a clip): server settings,
                                user choices, scheduling (local_notifier.dart is the only plugin file),
                                the card shown when the phone refused, and the reminders screen
  features/   abwab/            home: published abwab grid
              bab/              a bab's clips, paged; "suggest a clip" button
              clip/             one clip: time range, length, one button per link (watch the video / listen to the
                                audio: a play mark or headphones; the line under them names the apps), opening at the start
              suggest/          suggest form: a video link, an audio link or both; client and server field errors
                                (needs sign-in)
              suggestions/      my suggestions with their status in words
              account/          sign-in (Google with --dart-define ids; Apple later; dev sign-in in debug), profile
              admin/            dashboard (totals; abwab and their items side by side on wide screens),
                                new/edit bab, drag items into order, publish, clip editor (paste a link ->
                                fetch -> title/times/abwab), review queue for suggestions,
                                waiting-suggestions count (pending_reviews.dart)
  common/     format.dart       41:05 clocks, Arabic counting words, "بعد 6 أيام"
              messages.dart     Arabic error messages for every ApiException case
              widgets.dart      loading, error+retry, empty, pills, thumbnails, length tag and choice; the
                                editor's picture switch and «صورة من عندك» (a clip's own picture, doc 38)
              picture_picker.dart  picks a picture from the phone (image_picker), replaceable in tests
              form_scroll.dart  FormScroll (keeps every field built) + revealFirstError (scrolls to the error)
              sites.dart        a link's site, its Arabic name, and which field it belongs in (plain Dart)
              link_icon.dart    LinkIcon (watch: play mark, listen: headphones), LinkMarks (small icons on clip
                                cards), LinkLine
              link_field.dart   the video-link / audio-link form field, with its watch or listen icon
  core/                         HTTP client, ApiException, paging, session + token store, config
  api/                          SubulApi (public + signed-in), AdminApi
  models/                       one class per JSON shape
  dev/        scenarios/        the scenario kit: named API flows (browse, admin, suggest, review, links, length, security, seed)
              backend_check_screen.dart   runs them in the app (debug builds)
tool/         flutter-check.ps1, build-debug.ps1 (Android build check), build-release.ps1 (Play bundle),
              build-apk.ps1 (APK for testers), scenarios.dart (command-line runner)
assets/fonts/                   Noto Kufi Arabic (titles) and Tajawal (text), the Siraj design (doc 33); downloaded by
                                flutter-check (tool/flutter-check.ps1, tool/get-fonts.sh)
```

## Setup and checks (Windows)

- `flutter-check.bat`: installs Flutter (stable) into `%USERPROFILE%\.subul-tools\sdk\flutter` if missing (no admin rights),
  generates the platform folders (`flutter create .`, existing files kept), then runs `pub get`, `flutter analyze`
  and `flutter test`. Logs: `flutter-check.log`, `flutter-analyze.log`, `flutter-test.log`.
- `..\subul-backend\run-scenarios.bat [ids]`: starts the backend in dev mode with a throw-away database, runs the
  scenario kit against it (`dart run tool/scenarios.dart`), stops the backend. Report: `scenario-report.md` there.
- `..\subul-backend\start-demo.bat`: backend + demo data + this app in Edge, to try everything by hand.
- `..\subul-backend\check-all.bat`: backend tests, then this Flutter check, then every scenario.
  The scenarios and scripts are described in the backend README (Scenario kit).
- **On a real Android system** (`integration_test/`): the real app on an emulator or a phone (real engine,
  plugins, keyboard, fonts), signing in, suggesting and previewing an import against the dev backend.
  1. `..\subul-backend\run-scenarios.bat seed -KeepRunning`: the backend in dev mode with the demo data.
  2. Start one emulator: `%LOCALAPPDATA%\Android\Sdk\emulator\emulator.exe -avd <name> -no-snapshot`, with
     `Medium_Phone_API_37.0` (Android 17), `Subul_Android_10_API_29` or `Subul_Android_7_API_24` (the oldest
     Android the app installs on).
  3. `powershell -File tool\device-matrix.ps1 [-Only small,tablet]`: runs the tests in five shapes on the same
     device (phone; 360×640 dark at 130% text; 320×569 at 200% text; 800×1280 tablet, dark; landscape at 130%),
     then puts the device back. Each test prints the shape the app really got; a shape the app didn't get is
     **WRONG SHAPE**, not a pass. Report: `device-matrix-report-api<N>.md`; everything else: `device-matrix.log`.
  On emulator images without Google Play the script runs adb as root, so dark mode can be set on Android 7–10.

Last verified 7 Dec 2026 with Flutter 3.50.1 / Dart 3.14: see the WORKLOG in subul-handoff for the latest numbers.

Elsewhere: install Flutter (stable), then `flutter create . --org app.subul --project-name subul --platforms android,ios,web`,
`flutter pub get`, `flutter test`.

Material widgets come from the `material_ui` package (moved out of the Flutter SDK in 3.47): import
`package:material_ui/material_ui.dart`, not `package:flutter/material.dart`.

## Run against the local backend

1. Start the backend with the dev profile and a throw-away database: in `../subul-backend`,
   `SPRING_PROFILES_ACTIVE=dev mvn spring-boot:test-run` (no PostgreSQL install needed).
2. `flutter run` on the Android emulator. It reaches your computer at `http://10.0.2.2:8080`;
   `android/app/src/debug/AndroidManifest.xml` allows plain http for debug builds only.
   Desktop, web and the iOS simulator use `http://127.0.0.1:8080`.
3. حسابي › **فحص الخادم** (debug builds) runs the scenario kit against that backend; **Demo data** fills it with content.

The admin dashboard also runs in a browser on the laptop: `flutter run -d edge` (or `-d chrome`), sign in
with **دخول كمشرف** (dev backend), then حسابي › لوحة التحكم.

## The web version (N25)

The whole app also runs in a browser, served by the backend at `https://<server>/app/` (`/admin` leads there), for
anyone. It talks to the API on the same address, so no CORS setting is needed. No reminders or notifications on the web.

- **Sign-in:** Google draws its own button there (Google Identity Services) and the ID token goes to
  `POST /api/v1/auth/google` like the phone's. It uses the same Web OAuth client (`GOOGLE_SERVER_CLIENT_ID`), whose
  **Authorized JavaScript origins** in Google Cloud must list the server's address. Apple sign-in is not offered on
  the web.
- **Release:** `build-web.bat` builds it against `release.json` (`--base-href /app/`) and copies it into
  `../subul-backend/src/main/resources/static/app` (about 6 MB: CanvasKit, Flutter's ~37 MB drawing engine, is left
  out and loads from Google's CDN). Commit that with the backend and deploy.
- **Laptop test:** with the laptop server running, `build-web.bat dev` (dev login on) copies into the server's
  `target/test-classes`, then open `http://127.0.0.1:8080/app/`.

Another server: `flutter run --dart-define=API_BASE_URL=https://api.example.com --dart-define=DEV_LOGIN=false`.

## Errors

Every failed call throws `ApiException`:

| check                | meaning                                   | app should                     |
|----------------------|-------------------------------------------|--------------------------------|
| `isNetwork` (0)      | server not reached / timed out            | "check your connection" + retry|
| 400 + `fieldErrors`  | validation; field -> message              | show next to the form field    |
| `isUnauthorized`     | token expired or rejected (app signs out) | ask to sign in again           |
| `isForbidden`        | not an admin                              | hide admin actions             |
| `isNotFound`         | bab/clip unpublished or deleted           | go back, refresh the list      |
| `isConflict`         | duplicate slug, already reviewed, in use  | show `message`                 |
| `isRateLimited`      | daily suggestion limit                    | "try again tomorrow"           |
| `isUnavailable`      | Google/Apple sign-in not configured       | show `message`                 |

## Adding many clips at once

Dashboard › the upload icon (استيراد مقاطع). Copy rows from Google Sheets or Excel, header row included, and
paste. Columns, in any order, Arabic or English names: **الباب / bab**, **الرابط / link**, **العنوان / title**
(required), then **من / start**, **إلى / end**, **الملخص / summary**, **المصدر / source**. A source that does not
exist yet is created. The preview marks every row that has a problem; only good rows are imported, each with its own
result.

The same paste can carry the abwab (N24): with the columns **العنوان في الرابط / slug** and **وصف الباب / description**, a
row with a bab's name and its address or description but no link and no title is a bab row. A bab that does not exist
is created from it (it needs a free address); with **انشر الأبواب والمقاطع مباشرة** on, the sheet's abwab are
published too, and an existing bab takes the sheet's description. Clips go into existing abwab or into those the sheet
creates; a row with only a bab name (the template's empty rows) is skipped. The workbook to fill:
`subul-handoff/content/subul-abwab-and-clips.xlsx` (one sheet, «المحتوى»: each bab row, then its clip rows).

## Release build (Google Play)

One time, in this folder:
1. `android-sdk.bat`: installs the Android SDK under `%USERPROFILE%\.subul-tools\android-sdk` (accepts its licence).
2. `make-upload-key.bat`: creates the upload key in `%USERPROFILE%\.subul-keys` and `android\key.properties`, and
   prints its SHA-1 (also in `upload-key-fingerprints.txt`) for the Google sign-in Android client.
   **Back up both files.**
3. Copy `release.example.json` to `release.json`: the deployed backend's https address and the Google web
   client id. Never committed.

Each release: raise `version:` in `pubspec.yaml` (the number after `+` must grow), then `build-release.bat` →
`dist\subul-<version>.aab`, ready for Play Console › Testing. It is obfuscated; `build\symbols` reads its crash stacks.

To share with testers outside Play (a WhatsApp message, Drive): `build-apk.bat` → `dist\subul-<version>.apk`, one
universal APK built against the same `release.json`. Testers allow "install unknown apps" and tap it. It is signed
with the upload key, so once the app is on Play they must uninstall it before installing the Play version.

Store graphics: `store/icon-512.png`, `store/feature-1024x500.png`. The icon (the word سُبُل in Kufi, gold on night navy, N22) and every PNG of it on Android, iOS and the web are drawn by `tool/icon/render_icons_test.dart`: `flutter test tool/icon` rewrites them all (`--dart-define=PREVIEW=<folder>` only draws a preview sheet).

## CI

`ci/ci.yml` is the GitHub Actions workflow (analyze + tests on every push). `setup-ci.bat` copies it to
`.github/workflows/` before the first push; edit the copy in `ci/`.

## Not yet

- Apple sign-in (needs an Apple developer account); iOS builds need a Mac.
