# Status: bill_scan_spike

_Last updated 2026-12-04 13:05 IST._

## Snapshot

- **Phase 3** (accuracy test) is built. Set B (300 Hugging Face receipts) has been run on the emulator and on the OnePlus 11 (92% totals, 75% items, 227 ms average OCR). **The verdict waits on set A:** the owner's labelled bills. 2 draft labels are ready to check; 10–20 bills are needed.
- **Phase 2** (parser and Parsed tab) is built.
- **Phase 1** (capture, raw reading, size) is built and checked on the Pixel_9 emulator (Android 17, x86_64). Phone speed measured on a OnePlus 11 (cold 387–678 ms, warm 181–477 ms). **Still open:** a lower-end phone, and a first model download (the model was already present on both devices).
- **Set B** is downloaded and verified; listed, not extracted (see "Set B inspection").
- **Checks** (Flutter 3.44.8 / Dart 3.12.2):

  | Check | Result |
  |---|---|
  | `dart format lib test` | 0 changed |
  | `flutter analyze` | No issues found |
  | `flutter test` | 49 tests, all passed (OCR JSON, parser, scoring and verdict) |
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

## Phase 3 report (accuracy test)

### Built

- **Labels:** `docs/ground_truth_template.json`, plus `docs/ground_truth_example.json`, which is filled in for the synthetic bill.
- **Phone:** the **Test sets** screen runs every labelled image in the chosen `sets/` folders through OCR, the parser and a comparison with its label.
  - The report has one column per set, the one-line result at the top, and what was missed on each bill.
  - It is saved as `reports/report_<time>.md`, with a Copy button.
  - **Add to set A** on the result screen saves the image with a draft label.
- **Laptop tools:**
  - `tool/sample_hf.dart` takes the set B sample.
  - `tool/draft_labels.dart` makes drafts from saved OCR.
  - `tool/run_eval.dart` re-scores from the OCR the device saved.
  - `tool/bills.ps1 pushset|pullset A|B` moves sets and reports.
- **SOP:** §5 set A, §6 set B (source, "licence unspecified"), §7 running the test and reading the report.
- **Scoring:**
  - Total and date must match exactly.
  - Merchant: at least 80% alike, or one name holds the other.
  - Items are matched by amount. The items % in the pass marks is label items found with the right amount.
  - Tax lines are matched by amount and name.
  - Pass marks are applied to set A only. "Provisional" is added below 10 bills.
  - A case the brief left open (total and items pass, date below 85%) is called Reduced.
- **Checked by hand:** the synthetic bill against its example label (unit test). Four set B receipts (00003, 00436, 00867, 05022) against their images and OCR rows: every miss in the report is real.

### Set B: the Hugging Face sample

- **Extracted:** `dataset/receipts/` only (50,000 images plus labels, 5.7 GB) into git-ignored `data/hf/extracted/`.
- **Sampled:** 300 with seed 42, into `data/sets/B/` (38 MB).
- **All 50,000 labels** add up (items − discount + CGST/SGST/IGST = grand total). Their dates are spread evenly over 1970–2026.
- **What the sample looks like** (`data/sets/B_summary.txt`):
  - templates: thermal 170, invoice 106, "handwritten" 24;
  - shops: pharmacy, restaurant, grocery, bakery, supermarket;
  - paper: 58/80 mm thermal, long roll, A4;
  - 10 fonts, mostly monospace;
  - 4 date formats; 4 column orders;
  - 8.4 items per bill on average;
  - CGST + SGST on every receipt;
  - roughening: JPEG quality 214, rotation 200, noise 151, lighting gradient 130, background 117, blur 101, thermal fade 80;
  - small images: 268 of 300 under 200 KB, many only about 540 px wide.
- **Generator defect:** on some templates the totals' amounts are drawn one row below their labels. On receipt_00436, "Discount" sits beside the subtotal's amount and "CGST" beside the discount's. This lowers the tax-line and sum-check figures in a way real bills wouldn't.
- **141 of the 300 labels are dated before 2000.** The parser accepts only 2000–2099, so those receipts are left out of the date score.
- **Test only:** per the owner's rule, nothing was tuned on set B.

**Run on the emulator** (Pixel_9, x86_64; 4 Dec 2026, 805 s) and **on the phone** (OnePlus 11, CPH2447, Android 16; 4 Dec 2026, 76 s in all). Same images, labels and parser:

| | Emulator | Phone |
|---|---|---|
| Total correct | 276 / 300 (**92%**) | 275 / 300 (**92%**) |
| Date correct | 117 / 159 (74%); 33 of the 42 misses found no date at all | 118 / 159 (74%) |
| Merchant correct | 249 / 300 (83%) | 249 / 300 (83%) |
| Tax lines found | 399 / 600 (67%) | 398 / 600 (66%) |
| Items read / on the bills | 2,270 / 2,515 | 2,271 / 2,515 |
| Items with the right amount | 1,894 / 2,515 (**75%**) | 1,889 / 2,515 (**75%**) |
| Sum check passes | 72 / 300 (24%) | 72 / 300 (24%) |
| Average OCR time | 2,632 ms (slowest 5,681) | **227 ms** (slowest 395) |

- **Second phone** (vivo V2246, MediaTek Dimensity 7200 (MT6886), 8 GB RAM, Android 15; 5 Dec 2026, 56 s in all): total 274/300 (91%), date 115/159 (72%), merchant 253/300 (84%), tax lines 381/600 (64%), items with the right amount 1,891/2,515 (75%), sum check 71/300 (24%), **average OCR 161 ms** (slowest 569). Faster than the OnePlus 11 run, with the same APK; mid-range, so it is not the lower-end phone test.
- **Phone vs emulator:** the per-bill misses differ on about 50 receipts by a character or an item (the x86_64 and arm64 ML Kit libraries read some characters differently: receipt_20687's total was read on the emulator but not on the phone; receipt_30685's items were read better on the phone). The figures move by at most 0.2 percentage points. The phone's 227 ms average (warm, after the first image) fits the Phase 1 speed numbers.

- **Total correct by template family:** invoice 96% (102/106), thermal 94% (159/170), "handwritten" 62% (15/24).
- **Typical misses:**
  - "1" read as "I" in an amount ("INRI981.20");
  - quantity and rate glued into the name ("4Amul Milk", "Skg");
  - item lines in tiny print;
  - amounts drawn a row away from their labels.

### Set A: the owner's bills (decides the result)

- **Not run yet: no checked labels.** In git-ignored `bills/setA/`:
  - `bill01.jpg` and `bill01.second.jpg`: two photos of the Reliance bill, one label;
  - `bill02.jpg`: the café bill;
  - draft labels `bill01.draft.json` and `bill02.draft.json`, made from the parser's own reading. **They must be checked against the paper bills before use.**
- The card-slip fragment is left out: it isn't a bill.

## coined. preview (5 Dec 2026)

- **Built:** `lib/coined_preview/`: after a scan, **Use in coined.** opens a review screen in the coined. look (design system "coined." on Claude: cream/lilac page gradient, navy title, white cards, violet pills).
  - Every field is editable, and the sum check is worked out again after each edit.
  - Save as a `NEW TRANSACTION`, or `ADD TO EXISTING`: same amount within ₹1 and within 3 days is a likely match, chosen by default.
  - The transaction's detail shows its bill (photo, items, taxes), with **Edit bill**: the same review screen on the saved bill, saved back (and **Remove bill**). Editing a bill on a UPI/SMS transaction never changes the payment; a transaction made from the bill changes with it.
  - Mock transactions live in the app's `coined_preview/` folder.
- **Checked on the emulator:**
  - Petpooja screenshot: merchant corrected by hand, saved as a new transaction.
  - Frullato bill: matched to the sample ₹330 UPI payment on the same day ("Likely match · Same amount, same day"), and the bill added to it.
  - Tests: 61 pass (12 new for the editable bill, matching and the transaction JSON).
  - Edit bill (emulator): Frullato bill's wrapped names fixed ("Brownie Loaded", "Strawberry Delight"), saved, card shows "Edited". Tests: 67 pass.
- **OnePlus 11 (5 Dec):** the Petpooja screenshot was saved with no tax lines: the phone's OCR read SGST's "₹30.75" as **730.75** (the emulator read "F30.75"), so the sum check failed and the owner removed the wrong lines. Fixed by a tax-row check: when a row prints the taxable amount and rate ("1230.00@ SGST@2.5"), the tax must be base × rate, so 730.75 is put right to 30.75 (marked unsure) and the bill adds up on the phone's own OCR. Set B unchanged (tax lines 79%, sum checks 31%, totals 91%). `sets/P/` on the phone holds the screenshot as a one-bill set.
- **Handoff:** `docs/HANDOFF_COINED.md`: what to copy, the flow, why the sum check fails often (all-or-nothing; save the amount paid, let the user fix items), and the requirement that **transactions carry bill images** shown on the transaction's detail (storage, table, privacy and backup notes).

## Next

1. **Owner:** check the 2 drafts against the paper bills and save them as `bill01.json` and `bill02.json`. Add 8–18 more bills (SOP §5). Then `tool\bills.ps1 pushset A` and Run all on the phone (with set B too, for phone timings).
2. Write the verdict from set A, then the final Phase 3 report.
3. Still open from Phase 1: a lower-end phone (SOP §3); the first-use download time of the unbundled model.

## coined. preview v2: the "Split by items" canvas (8 Dec 2026)

- **Built** from the owner's design canvas "coined. · Split by items" (claude.ai): Home (Recent activity with **Add bill** chips), the scanner's **PAY QR / SCAN BILL** switch, **Add transaction** (Scan bill / Type items), **Which payment?** (one clear match added without asking, with Undo), **Bill items** (qty, charges, "Matches the ₹X you paid"), **Bill ≠ payment** sheet, the transaction with its bill (Edit, Remove bill), **Split by items** (pick a person, units, charge rules, Rest is mine), the person screen (owes, request message, Settle all). Replaces the 5 Dec review screen.
- **Owner's choices (8 Dec):** keep the bill photo on the transaction (the canvas said "photo not kept"); build both flows (saving a bill and splitting).
- **Split maths** (`split_math.dart`): paise-exact, leftovers to the payer; the canvas's own numbers come out (Riya ₹506, Kabir ₹484, you ₹396).
- **Not built:** EVEN and EXACT splits (coined. has them today; the switch shows them), PAY QR, Income, real contacts, sharing the request (copied to the clipboard instead: sharing needs a new dependency). Fonts and icons are still stand-ins (system font, Material icons).
- Tests: 68 pass (the preview's rewritten for the new model).
- **Checked on the emulator (9 Dec, x86_64 release):** Home and its chips; the Chai Kona transaction and split (units 1/2/0 gave Riya ₹682 and Kabir ₹308, sums exact); the charge rule sheet (₹63 → ₹18/₹31/₹14); Riya's screen; the scanner → gallery → Frullato bill, added to the ₹330 payment without asking, photo kept, Undo; a ₹552 bill on the ₹330 payment ("You paid ₹222 less", nothing pre-picked); a bill with no payment → a new transaction → Split by items. Fixed while checking: stacked avatars were clipped; your own avatar disappeared on the selected chip.
- **Parser fixes (9 Dec), from what the emulator showed:**
  - **Wrapped names on numbered bills.** A text-only line went to the item below it. On the Frullato bill the amounts are on the first line, so "Loaded" belongs to item 1, not item 2. Now, between serials n and n+1, the line ends item n. Bills that print the amounts on the last line, or the quantity first, still join to the item below. Checked on the phone's own OCR: "Brownie Loaded", "Strawberry Delight"; Ichiraku and Maskawala are unchanged.
  - **"285.0e":** a 0 read as "e" in the decimals is repaired. The rate is then read as a number and leaves the name ("Amul Butter 500g", "Fortune Sunflower Oil 1L").
  - Tests: 72 pass.
- **Phone font size:** with a large system font, the nav label "Transactions" wrapped onto two lines. It now shrinks to fit on one line. The "Which payment?" list (two candidates) was not shown on the emulator; there's no matching photo there. It is covered by tests.


## coined. preview: split form v3 (12 Dec 2026)

- **From** the owner's updated canvas (split form v3, `MainV2`) and their Claude Code prompt for coined. The prompt is written for the coined. repo; this test app never touches coined., so v3 is built in the preview here. The prompt's database parts (migration, `split_shares`, settlements) belong in coined. and are not built.
- **Screen** (`split_screen.dart`): everything starts as yours; name chips on each item; − / + per person on quantity items; a note line under each item (amber ring when an item or unit has no one); WHO'S IN with a dashed + Add; Tax & charges · Change ›; the pinned bar with each total (zero greyed), the status line and Save split (off until valid). "Edit items", "Rest is mine" and the old "pick a person" are gone, as in v3.
- **Maths** (`split_math.dart`): the spec's rules, in whole paise. Leftover paise go payer first, then in order; charges in proportion use largest remainder; any final difference goes to the payer, against the **amount paid**. One choice the spec leaves open, taken from the design's prototype: while an item has no one, its part of the charges is held back rather than loaded onto the others.
- **Also:** Riya and Kabir have the design's colours (lilac, peach); the hash had given both peach.
- **Checked on the emulator:** the all-yours default (₹552 bill: "All yours so far…", Save off); the valid 3-way split (Chai Kona: ₹396 / ₹506 / ₹484, Save on); an item with no one (₹396 / ₹242 / ₹484, "₹240 has no one yet · 1 item"); 2 of 3 coffees given out ("1 of 3 still to give out"); the charges sheet. Tests: 77 pass.
- **Not checked on the phone:** it was disconnected.
