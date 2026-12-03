# Status: bill_scan_spike

_Last updated 2026-12-03 15:55 IST._

## Snapshot

- **Phase 1** (capture, raw reading, size) is built and checked on the Pixel_9 emulator (Android 17, x86_64). **Still open:** speed and the unbundled model's first download on the owner's phone (no phone connected yet).
- **Set B download** (Hugging Face `dataset.rar`, 33,165,812,955 bytes) is running into `data/hf/` (git-ignored); about 1 h 50 min at about 4.9 MB/s, started 15:35.
- **Checks** (Flutter 3.44.8 / Dart 3.12.2):

  | Check | Result |
  |---|---|
  | `dart format lib test` | 0 changed |
  | `flutter analyze` | No issues found |
  | `flutter test` | 1 test, passed (OCR JSON round trip) |
  | `flutter build apk --release` (bundled and unbundled) | Built |
  | `aapt2 dump permissions` (both builds) | No INTERNET, no ACCESS_NETWORK_STATE, no CAMERA; only Android's internal `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` |

## Phase 1 report

### Capture and reading (emulator)

- **Pick from gallery → OCR:** a synthetic printed bill (900 × 1300 px) gives 36 lines; boxes sit on the text (EXIF handled); per-line confidence 0.44–0.91, average 0.78.
- **Scan bill:** Google's document scanner opens with no camera permission and no app INTERNET permission (its module comes through Play services), captures, and returns a JPEG that is read.
- **The API gives confidence and angle** for every line, element and symbol (`TextLine.confidence`, `.angle`; plugin 1.0.3, ML Kit text-recognition 16.0.1).
- **What OCR returns (input for Phase 2):** blocks come column by column, not row by row (all names, then the qty/rate column, then amounts), so the parser must rebuild rows from positions. The dotted zeros of the Consolas font were read as "e" ("285.0e"); one quantity ("2") was missed; "−10.00" came back as "−10.0".

### Size (release APKs, MB = MiB; difference from the empty app in brackets)

| Variant | Universal | arm64-v8a | armeabi-v7a | x86_64 |
|---|---|---|---|---|
| V0 empty Flutter app | 40.6 | 14.3 | 11.6 | 15.6 |
| V1 + text recognition (bundled) | 71.0 (+30.5) | 27.0 (+12.7) | 20.2 (+8.6) | 28.8 (+13.2) |
| V2 + document scanner | 71.1 (+30.5) | 27.1 (+12.8) | 20.3 (+8.7) | 28.9 (+13.2) |
| V3 = V2 with the model unbundled | 41.7 (+1.1) | 15.2 (+0.9) | 12.5 (+0.9) | 16.5 (+0.8) |
| V4 = V2 + Devanagari (reference) | 71.7 (+31.1) | 27.7 (+13.4) | 20.9 (+9.3) | 29.5 (+13.8) |
| This app, bundled | 76.5 (+35.9) | 28.8 (+14.5) | 22.2 (+10.5) | 30.7 (+15.1) |
| This app, unbundled | 47.0 (+6.4) | 16.9 (+2.6) | 14.4 (+2.7) | 18.3 (+2.7) |

- **What makes up the bundled cost:** one native library, `libmlkit_google_ocr_pipeline.so` (10.8 MB per ABI), plus about 1 MB of Latin models and about 0.6 MB of code. The document scanner adds about 0.06 MB, because it lives in Play services.
- **Devanagari** reuses the same native library and adds its models only (Devanagari and Bengali, about 0.6 MB).
- **The spike app** is bigger than V2 by `image_picker`, the UI and a larger Dart snapshot.
- **What a coined. user downloads:** Play Store users get one ABI split, so the arm64-v8a column applies: **+12.8 MB bundled, about +0.9 MB unbundled.**
- **The empty Flutter 3.44 app's** `libflutter.so` alone is 11 MB.
- Reproduce: `tool/size_probe/size_probe.ps1` → `build/size_probe/sizes.csv`. The spike-app rows come from `flutter build apk --release [--split-per-abi]`, with and without `BILL_SCAN_OCR=unbundled`.

### Unbundled model (Google Play services)

- **The override works with the Flutter plugin.** Exclude `com.google.mlkit:text-recognition` and add `com.google.android.gms:play-services-mlkit-text-recognition:19.0.1`. The plugin's calls are the same API, so it compiles, and in a release build it reads the same 36 lines. Built with `BILL_SCAN_OCR=unbundled` (its own app id, `…bill_scan_spike.unbundled`, so it installs beside the bundled app).
- The manifest asks Play services to fetch the module at install time (`com.google.mlkit.vision.DEPENDENCIES = ocr`). The app itself needs no INTERNET permission for this.
- **First-use download time: not measured; the model was already present on both devices.** On the OnePlus 11 the read 15 s after install loaded the module at once (Play services `dl-MlkitOcrCommon.optional_264531100400.apk`, OCR module version 264531001). On the emulator the module (`dl-MlkitOcrCommon.optional_264330100800.apk`) was already on the device, so the first read right after a reinstall needed no wait. Play services keeps the module and shares it between apps, even after an uninstall. The app retries for up to 5 minutes while ML Kit says the model is downloading, and records the wait (`model_wait_ms` in `timings.csv`, and on screen).
  - To measure it, the unbundled APK has to go on a phone that has never had the module. Your phone may already have it, if another app has fetched it.

### Speed

- **Emulator only** (x86_64, which says nothing about a phone): 1.4–2.3 s cold, 0.4–2.3 s warm, with Gradle builds running alongside.
- **Phone:** OnePlus 11 (CPH2447), Android 16, arm64, 16 GB RAM, a top-end phone, so these are best-case figures. Bundled build, 3 Dec 2026, 4 real bills read by the owner:

  | Source | Image | Lines | ms |
  |---|---|---|---|
  | Gallery (camera original) | 3120 × 4160 | 110 | 678 (cold) |
  | Gallery | 900 × 1600 | 8 (read badly) | 181 (warm) |
  | Gallery | 900 × 1600 | 144 | 477 (warm) |
  | Scan bill (camera) | 1589 × 2731 | 25 | 387 (cold, after an app restart) |

  - Range: **cold 387–678 ms, warm 181–477 ms**, well under a second.
  - The bad read was a 900 × 1600 gallery image (likely compressed or forwarded). Its cause can't be checked until it is saved as a fixture.
  - The unbundled build's first read on the phone was 399 ms cold (test image), with no model wait.
- **Lower-end phone:** pending. See `docs/SOP.md` §3.

### Problems found and fixed

- **R8 full mode broke ML Kit in release builds**: `InputImage.fromFilePath` threw an NPE in vision-common's logger. Fixed with keep rules (`android/app/proguard-rules.pro`). **coined. will need the same rules.**
- **Kotlin incremental compile fails** with the project on E: and the pub cache on C:. Fixed with `kotlin.incremental=false`.
- **`resValue` needs `buildFeatures { resValues = true }`** with AGP 9.

## Next

1. Phone: the speed test (SOP §3); the unbundled first-use download timing, if the module isn't already on the phone.
2. After the download: SHA-256 check, `UnRAR l` listing, folder structure and two receipt labels (Phase 3, step B2), shown before anything is extracted.
3. Phase 2 (parser) on the owner's go-ahead.
