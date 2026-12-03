# Status: bill_scan_spike

_Last updated 2026-12-03 17:05 IST._

## Snapshot

- **Phase 2** (parser and Parsed tab) is built; awaiting the go-ahead for Phase 3.
- **Phase 1** (capture, raw reading, size) is built and checked on the Pixel_9 emulator (Android 17, x86_64). Phone speed measured on a OnePlus 11 (cold 387–678 ms, warm 181–477 ms). **Still open:** a lower-end phone, and a first model download (the model was already present on both devices).
- **Set B** is downloaded and verified; listed, not extracted (see "Set B inspection").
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

## Phase 2 report (parser)

- **`lib/parser/`**, pure Dart (no Flutter or ML Kit imports), copyable into coined.:
  - `bill_line.dart`: the input type.
  - `rows.dart`: row rebuilding with skew correction from line angles.
  - `amounts.dart`: amounts in integer paise.
  - `dates.dart`: dates, day first.
  - `bill_parser.dart` and `parsed_bill.dart`: the parser and its output.
- **Output:** merchant, date, items (name, quantity, rate, amount), tax lines (CGST/SGST/IGST/UTGST/GST/VAT/cess/service charge), discount, round-off, subtotal and total.
  - Each field has a sure/unsure flag with reasons.
  - The sum check tries tax added or included, discount subtracted or already in the prices, and either sign of an unsigned round-off. It passes within ₹1.
- **Screen:** the result screen has a Parsed tab beside Raw text. Unsure fields are highlighted, with the reason in words, and the sum check is spelled out.
- **Tests:** 31, all passing (`flutter test`; no device, no images). They cover the synthetic bill's real OCR output and hand-built bills for each rule.
- **First real bills** (the owner's own; photos and OCR in git-ignored `bills/`, never committed; read on the emulator, same ML Kit model):

  | Photo | Result |
  |---|---|
  | Supermarket bill, WhatsApp copy (900 × 1600) | Date ✓, total ✓, **all 18 items with qty × rate ✓**, sum check passes to the paisa (discount already in prices). Merchant only approximate ("Reilance Retaii Linited") |
  | Same bill, sharper photo | Date ✓, total ✓, 16 of 18 items (2 lost to OCR damage), sum check fails by ₹88.97, so it is correctly flagged unsure. Merchant not found |
  | Café bill (camera) | Everything ✓: merchant, date, 2 items (one name wrapped), subtotal, total (₹ read as "E"), sum check passes |
  | Card-payment slip fragment | Not a bill (8 lines) |

- **Rules learned from these bills:**
  - ML Kit reports angle 0 for short lines, so skew comes from non-zero angles only.
  - Loose keyword spelling ("Totai Anount", "Uaiue", "C6ST").
  - ₹ read as E/F; a decimal point read as "-" or a space.
  - HSN codes are never amounts.
  - Quantity × rate is matched to the paisa.
  - GST-slab headings and Qty/Items count rows sit inside the item list.
  - A numbers-only row joins its name row; an amount can slip onto the next row.
  - The discount may already be in the item prices.
  - Merchant: a top line with a business word wins.

## Set B (Hugging Face) inspection

- `dataset.rar` downloaded on 3 Dec 2026: 33,165,812,955 bytes. **SHA-256 matches** Hugging Face's (`9eba53d5…a161`).
- **Listing** (WinRAR `UnRAR l`; nothing extracted yet): 331,973 entries, 51.5 GB unpacked, in `dataset/{receipts,invoice,bank_statement}/output/{images,labels}`.
  - **No train/validation/test split exists**, unlike the layout the dataset card suggests.

  | Folder | Images | Labels | Unpacked |
  |---|---|---|---|
  | receipts | 50,000 JPEG | 50,000 JSON | 5.57 GB + 0.15 GB |
  | invoice | 50,000 | 50,000 | 7.13 GB + 0.12 GB |
  | bank_statement | 81,960 (multi-page) | 50,000 | 34.1 GB + 0.9 GB |

- **The receipts are synthetic.** Each label includes the template that drew it (`layout_spec`: font, columns, paper width, date format) and `augmentations_applied` (noise, thermal fade, slight rotation, JPEG quality).
  - The contents are invented: names, addresses, implausible prices, dates as old as 1990.
  - Amounts are in rupees, with CGST/SGST/IGST and a discount. Both sample labels add up.
  - So set B tests parsing across many printed layouts, not real-photo conditions (creases, curvature, phone cameras). Set A remains the deciding test.

## Next

1. Phone: the speed test (SOP §3); the unbundled first-use download timing, if the module isn't already on the phone.
2. After the download: SHA-256 check, `UnRAR l` listing, folder structure and two receipt labels (Phase 3, step B2), shown before anything is extracted.
3. Phase 2 (parser) on the owner's go-ahead.
