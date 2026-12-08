# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

`bill_scan_spike` is a standalone Android-only Flutter test app. It finds out whether on-device Google ML Kit text recognition reads printed Indian bills well enough for a "Scan bill" feature in coined. (repo `E:\Projects\Fyntrest\brokd`, app id `com.fyntrest.coined`), and how much it adds to the app's size. The bill parser (`lib/parser/`, Phase 2) is pure Dart so it can be copied into coined. as is.

- **Stack:**
  - Flutter 3.44 / Dart 3.12 (`sdk: ^3.12.2`)
  - Plain Material UI with `setState`, no state-management package. Exception: `lib/coined_preview/` copies the coined. look (tokens from the Claude design system "coined."), as the owner asked on 5 Dec 2026
- **Allowed dependencies:** `google_mlkit_text_recognition`, `google_mlkit_document_scanner`, `image_picker`, `path_provider`; dev: `flutter_lints`, `flutter_test`. **Ask before adding any other.**
- **SDK levels:** `minSdk = flutter.minSdkVersion` (24) and `targetSdk = flutter.targetSdkVersion` (36), the same as coined.
- **Work is phased** (1: capture, raw OCR, size; 2: parser; 3: accuracy test). Stop after each phase with a report and wait for the owner's go-ahead.
- **Status:** `STATUS.md` holds the current status, check results and next steps. `docs/SOP.md` is the tester's guide.
- **Never** read from or write to the coined. repo (`brokd`).
- **Git:** commit to this repo (branch `main`, remote `origin` = github.com/ParthAgre/bill_scan_spike). **The owner does every push; never push.** Before each commit, check that nothing from `bills/`, `device/` or `data/` is staged.

## Privacy and network

- **No INTERNET permission in the release app.** ML Kit's logging library (`com.google.android.datatransport:transport-backend-cct`) adds `INTERNET` and `ACCESS_NETWORK_STATE`; `src/main/AndroidManifest.xml` removes both with `tools:node="remove"`. Check with `aapt2 dump permissions build/app/outputs/flutter-apk/app-release.apk` (see Commands).
  - `src/debug/AndroidManifest.xml` keeps INTERNET, because `flutter run` needs it. Tests on a phone use the release APK.
  - Model and document-scanner downloads happen inside Google Play services, not the app.
- Photos are never uploaded. Files the app writes stay in its own folder: `/sdcard/Android/data/com.fyntrest.bill_scan_spike/files/` (`fixtures/`, `timings.csv`; Phase 3: `sets/`, reports).

## Hugging Face dataset (Phase 3, set B)

`devpatel18042004/receipts-invoices-bank-statements`: licence and origin **unspecified**.

- **Test only.** It measures accuracy. Parser rules are tuned on set A (the owner's own bills) only, never on set B's failures (owner, 3 Dec 2026).
- Never commit dataset files or anything derived from them (`.gitignore`: `/data/`, `sets/`, `*.rar`). Never put them into coined.; never train anything on them.

## Commands (verified on this machine)

```bash
flutter pub get
flutter analyze
flutter test
dart format lib test
flutter build apk --release                    # signed with the debug key (test builds only)
"$LOCALAPPDATA/Android/Sdk/build-tools/36.0.0/aapt2.exe" dump permissions build/app/outputs/flutter-apk/app-release.apk
BILL_SCAN_OCR=unbundled flutter build apk --release   # model via Play services; app id …bill_scan_spike.unbundled
powershell -ExecutionPolicy Bypass -File tool/size_probe/size_probe.ps1   # size table → build/size_probe/sizes.csv
cd android && JAVA_HOME="/e/Softwares/Android Studio/jbr" ./gradlew --stop   # free memory after builds
```

- **Emulator:** `flutter emulators --launch Pixel_9`. It has Play services: the document scanner opens (virtual camera scene) and its gallery import works.
- **Install and launch:** `adb install -r build/app/outputs/flutter-apk/app-release.apk`, then `adb shell monkey -p com.fyntrest.bill_scan_spike -c android.intent.category.LAUNCHER 1`.
- **adb in Git Bash:** set `MSYS_NO_PATHCONV=1`, or paths like `/sdcard/ui.xml` get rewritten.

## Architecture

- `lib/models/ocr_result.dart`: plain OCR data (blocks → lines with box, confidence, angle), JSON round-trip. No ML Kit types, so the parser and its fixtures don't depend on the plugin.
- `lib/services/ocr_service.dart`: one `TextRecognizer(latin)` for the app's life; times `processImage` (first call = cold).
- `lib/services/app_files.dart`: the app's external files folder, `timings.csv`.
- `lib/screens/result_screen.dart`: image with line/block boxes (`CustomPaint`, scaled from the displayed image's size, EXIF applied), timing, per-line confidence, raw text, "Save as fixture" (JSON + JPEG into `fixtures/`).
- `lib/parser/` (Phase 2): pure Dart, no Flutter or ML Kit imports. Money is integer paise parsed from strings, never `double` (coined.'s splits use `amountPaise`).
- `lib/coined_preview/` (5–8 Dec 2026): what coined. would do with a bill, built from the owner's design canvas "coined. · Split by items" (bill photo kept, the owner's choice). `coined_home.dart` (Home, Add transaction, lists, nav wiring), `bill_flow.dart` (scanner PAY QR / SCAN BILL, read, route), `match_screen.dart` (Which payment?), `bill_items_screen.dart` (items, charges, check against the amount paid, Bill ≠ payment), `txn_screen.dart` (a transaction with its bill and split), `split_screen.dart`, `person_screen.dart`. Pure Dart: `ledger.dart` (model, matching), `split_math.dart` (paise-exact shares), `bill_draft.dart` (parser reading → bill). `ledger_store.dart`: JSON and photos in the app's `coined_preview/`. `coined_ui.dart`: stand-in tokens and widgets. Mock data only. `docs/HANDOFF_COINED.md` is the handoff.
- `lib/eval/` (Phase 3): labels (`ground_truth.dart`), scoring one bill (`score.dart`), the per-set summary, verdict and markdown report (`report.dart`), and reading a set folder (`test_set.dart`). Test-app only; not for coined. Used by `screens/test_run_screen.dart` on the phone and by `tool/run_eval.dart` on the laptop. Sets live in the app's `sets/<name>/`, on the laptop in `bills/setA/` and `data/sets/B/` (both git-ignored); see `docs/SOP.md` §5–7.

## Gotchas

- **Kotlin incremental compile fails across drives** (project on E:, pub cache on C:): "Could not close incremental caches". `android/gradle.properties` sets `kotlin.incremental=false`.
- **R8 full mode broke ML Kit** in release builds: `InputImage.fromFilePath` threw an NPE in vision-common's logger (`zzmj.<init>`). `android/app/proguard-rules.pro` keeps ML Kit, its internal `mlkit_*` packages, datatransport and Firebase components; it also `-dontwarn`s the Chinese/Devanagari/Japanese/Korean recognizers the plugin references as `compileOnly`. Always test recognition on a **release** build after changing dependencies or rules.
- **PowerShell 5.1 `-Encoding utf8` writes a BOM**, which breaks `build.gradle.kts` (Kotlin DSL: "Unresolved reference 'compilerOptions'"). Write files with the Write tool, or with `New-Object System.Text.UTF8Encoding($false)`.
- **Unbundled build** (`BILL_SCAN_OCR=unbundled`, read in `android/app/build.gradle.kts`): excludes `com.google.mlkit:text-recognition`, adds `play-services-mlkit-text-recognition`, sets the `com.google.mlkit.vision.DEPENDENCIES` meta-data to `ocr` and the app id to `…unbundled`. `resValue` (app name) needs `buildFeatures { resValues = true }`. Play services keeps the OCR module on the device after uninstall, so the first-download wait can only be measured on a device that never had it.
- **uiautomator dump hangs** while a progress spinner animates; use `adb exec-out screencap -p` instead.
- **De-obfuscate release stack traces** with `cmdline-tools/latest/bin/retrace.bat build/app/outputs/mapping/release/mapping.txt trace.txt`.
- **Photo picker on the emulator** shifts its grid when the "only the photos you select" notice appears; take a fresh UI dump before tapping.
