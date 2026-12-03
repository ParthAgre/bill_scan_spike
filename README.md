# bill_scan_spike

A standalone Android test app. It checks whether Google ML Kit's on-device text recognition can read printed Indian bills well enough for a "Scan bill" feature in coined., and how much it adds to the app's size. It is separate from the coined. repo; only the pure-Dart bill parser (`lib/parser/`, Phase 2) is meant to be copied across.

Other docs:

- `docs/SOP.md`: how to install and test (for the tester).
- `STATUS.md`: current state, check results and the phase reports.
- `CLAUDE.md`: conventions for working on the code.

## Run it

Requirements: Flutter 3.44 / Dart 3.12 and an Android device or emulator with Google Play services.

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

The release APK is signed with the Android debug key. That is fine for installing over USB for testing; it can't go to the Play Store, and it doesn't need to.

## What it does (Phase 1)

- **Scan bill:** Google's document scanner (auto-crop, flattening, shadow removal, gallery import; no camera permission), one JPEG page.
- **Pick from gallery:** the raw photo, for comparison.
- **Result screen:** the image with ML Kit's line or block boxes, recognition time (cold or warm), each line's confidence, and the raw text. "Save as fixture" stores the OCR result as JSON plus the image in the app's folder.

No network: the release app has no INTERNET permission. Nothing is uploaded.

## Unbundled build

`BILL_SCAN_OCR=unbundled flutter build apk --release` builds a variant that gets the OCR model from Google Play services (`play-services-mlkit-text-recognition`) instead of bundling it. It has its own app id (`com.fyntrest.bill_scan_spike.unbundled`), so it installs beside the normal build.

## Size probe

`tool/size_probe/size_probe.ps1` builds five small apps that differ only in their ML Kit dependencies (empty; + text recognition; + document scanner; unbundled model; + Devanagari) and writes the APK sizes to `build/size_probe/sizes.csv`.
