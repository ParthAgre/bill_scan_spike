# SOP: bill_scan_spike

How to install the test app, read bills with it, and run the accuracy test (Phase 3) on your own bills (set A) and the Hugging Face sample (set B).

## 1. Install

1. On the phone: Settings → About phone → tap **Build number** 7 times, then Settings → Developer options → turn on **USB debugging**.
2. Connect the phone by USB and accept the "Allow USB debugging?" prompt.
3. On the laptop, in `E:\Projects\Fyntrest\bill_scan_spike`:

   ```bash
   adb devices                      # the phone should be listed as "device"
   flutter build apk --release      # skip if build/app/outputs/flutter-apk/app-release.apk is current
   adb install -r build/app/outputs/flutter-apk/app-release.apk
   ```

4. Open **Bill scan spike** on the phone.

The app has no internet permission; photos never leave the phone. The document scanner's own module comes through Google Play services.

## 2. Read a bill

- **Scan bill:** opens Google's document scanner. Point at the bill and let it auto-capture (or press the shutter), adjust the corners if needed, then **Done**. The gallery button inside the scanner imports an existing photo and still crops and flattens it.
- **Pick from gallery:** reads a photo as it is, with no cropping or cleaning. Use it on a plain photo of the same bill to compare.

The result screen shows:

- **Recognition time** in ms. "cold, first call" is the first bill after the app starts (the model loads); later bills are "warm".
- The image with **red line boxes** (or blue block boxes). Each box should sit on its text.
- **Lines** with ML Kit's confidence (0–1). Below 0.70 is shown in red.
- **Raw text**, with a Copy button.
- The **Parsed** tab: merchant, date, total, items, tax lines, discount, round-off and the sum check. A field the parser isn't sure of is highlighted, with the reason written under it.
- The list icon (top right), **Add to set A**, copies the image into set A with a draft label (see §5).
- The save icon (top right) stores the result as a **fixture**: a JSON file plus the image, used for the parser's tests. Cover personal details on the bill before you photograph it.

## 3. Speed test (Phase 1)

Every recognition is appended to `timings.csv` in the app's folder.

1. Force-stop the app (long-press the icon → App info → Force stop), then open it again so the first bill is a cold start.
2. Read at least 5 different bills with **Scan bill**, then the same 5 with **Pick from gallery**.
3. Pull the log and note the phone model:

   ```bash
   adb pull /sdcard/Android/data/com.fyntrest.bill_scan_spike/files/timings.csv device/
   adb shell getprop ro.product.model
   adb shell getprop ro.build.version.release
   ```

Columns: time, source (`scan` or `raw`), call number, cold or warm, ms, lines found, image width and height.

### On a lower-end phone

Repeat section 3 on the cheapest Android phone available, ideally 3–4 GB RAM with an entry-level chip (for example a Redmi A-series, Samsung Galaxy A0x/M0x or a 4–5-year-old phone), with Android 7 (API 24) or later and Google Play services.

- Install the same release APK and do 3 rounds: force-stop, then read the same 5 bills. That gives 3 cold and 12 warm times per source.
- Record: phone model, RAM, Android version, the median warm time and the slowest cold time, for `scan` and `raw` separately.
- Also note how long the document scanner takes to open the first time (its module may download through Play services), and whether the phone gets noticeably slow or warm.
- Rough guide: a warm read under about 1.5 s feels fine; over 3 s needs a progress message in coined.

### Unbundled model: first-use download

The unbundled build gets the OCR model from Google Play services instead of carrying it (about 12 MB smaller per phone). It installs as a second app, **Bill scan (unbundled)**.

```bash
BILL_SCAN_OCR=unbundled flutter build apk --release      # Git Bash
# PowerShell: $env:BILL_SCAN_OCR='unbundled'; flutter build apk --release; Remove-Item env:BILL_SCAN_OCR
adb install build/app/outputs/flutter-apk/app-release.apk
```

Rebuild without the variable afterwards to get the normal (bundled) APK back.

1. Note the time of the install, open the app straight away and read a bill with **Pick from gallery**.
2. If the model is still downloading, the app waits (up to 5 minutes) and the result screen says "Waited … ms for the model download". The wait is also in `timings.csv` (`model_wait_ms`) of the unbundled app's folder, `/sdcard/Android/data/com.fyntrest.bill_scan_spike.unbundled/files/`.
3. No wait means the module was already on the phone. Play services shares it between apps and keeps it after uninstall, so the download can only be timed on a phone that has never had it.

## 4. Getting files off the phone

Everything the app writes is in `/sdcard/Android/data/com.fyntrest.bill_scan_spike/files/`:

```bash
adb pull /sdcard/Android/data/com.fyntrest.bill_scan_spike/files/fixtures device/fixtures
```

The `device/` folder is git-ignored, so bill photos are never committed. Reports (§7) go to `reports/` in the same folder.

## 5. Set A: your own bills and their labels

Set A decides the result, so it should be **10–20 different printed bills**, from different shops and kinds of shop (supermarket, restaurant, pharmacy, fuel, kirana). Before photographing a bill, cover personal details (name, phone, card or UPI numbers, loyalty IDs). The photos and labels live in `bills/setA/` on the laptop, which is git-ignored and never committed.

**Files.** Each bill gets an id (`bill03`) and:

| File | What |
|---|---|
| `bill03.jpg` | A photo of the bill (gallery or camera) |
| `bill03.scan.jpg` | Optional: the same bill through **Scan bill**, scored as "scan" |
| `bill03.second.jpg` | Optional: any further photo; every image named `bill03.….jpg` uses the same label |
| `bill03.json` | The **label**: what the paper bill really says |

**Writing a label.** Copy `docs/ground_truth_template.json` to `bill03.json`; `docs/ground_truth_example.json` is a filled one.

- `merchant`: the shop's name as printed at the top.
- `date`: `"YYYY-MM-DD"` (a bill printed 03/12/26 is `"2026-12-03"`).
- `total`: the amount actually paid (Grand Total / Net Amount / Amount Payable).
- `items`: every line item, in order: `name`, `qty` and `rate` as printed (null if not printed), and `amount`, the line's amount.
- `taxes`: one entry per tax line (CGST, SGST, IGST, GST, VAT, Cess, Service charge) with its amount.
- `discount` (a positive amount) and `round_off` (signed: `"-0.80"`), or null.
- Amounts are text with two decimals, no commas or ₹: `"1234.50"`. A field the bill doesn't print is `null` and is then not scored.

**Drafts save typing.** A draft (`bill03.draft.json`) is the parser's own reading, filled into the label format. **Check every field against the paper bill, fix it, save it as `bill03.json` and delete the draft.** A draft copied without checking makes the parser look better than it is. Drafts are never scored.

- On the phone: open a bill (Scan bill or Pick from gallery), then **Add to set A** (list icon). It saves `bill_<time>.jpg` (or `.scan.jpg`) and a draft into the phone's `sets/A/`. Bring both to the laptop with `tool\bills.ps1 pullset A`.
- On the laptop, from saved OCR: `dart run tool/draft_labels.dart bills/fixtures/<name>.json --out bills/setA`, then rename the photo to match.

**Push set A to the phone** after adding or fixing labels:

```powershell
powershell -ExecutionPolicy Bypass -File tool\bills.ps1 pushset A
```

## 6. Set B: the Hugging Face sample

**Source:** [huggingface.co/datasets/devpatel18042004/receipts-invoices-bank-statements](https://huggingface.co/datasets/devpatel18042004/receipts-invoices-bank-statements). **Licence unspecified.** Internal testing in this app only:

- never commit it or anything made from it (`data/` is git-ignored);
- never put it into coined.;
- never tune the parser or train anything on it. Set B only measures; parser rules come from set A.

The receipts are **synthetic**: drawn from templates with invented shops, prices and dates (1970–2026), then roughened (noise, blur, fading, slight rotation, JPEG artefacts). They test many printed layouts, not real phone photos.

1. **Disk:** the archive is 33.2 GB; the receipts unpack to 5.7 GB (everything would be 51.5 GB). Check the free space on E: first.
2. **Download** `dataset.rar` into `data/hf/` and compare its SHA-256 with the one on the Hugging Face file page: `certutil -hashfile data\hf\dataset.rar SHA256`.
3. **Extract only the receipts** (there is no train/test split), in Git Bash:

   ```bash
   cd data/hf && mkdir -p extracted
   "/c/Program Files/WinRAR/UnRAR.exe" x -o+ dataset.rar 'dataset\receipts\*' 'E:\Projects\Fyntrest\bill_scan_spike\data\hf\extracted\'
   ```

4. **Sample 300** with a fixed seed (the same 300 every time), converting the labels to our format:

   ```bash
   dart run tool/sample_hf.dart            # defaults: --n 300 --seed 42
   ```

   It writes `data/sets/B/` (an image and a label per receipt) and `data/sets/B_summary.txt`, which describes the sample: layouts, fonts, roughening, items per bill. Labels dated before 2000 get no date (the parser only accepts 2000–2099), so the date score covers the rest.
5. **Push** (38 MB): `powershell -ExecutionPolicy Bypass -File tool\bills.ps1 pushset B`

## 7. Run the test and read the report

1. On the phone: **Test sets (accuracy)**. Each folder under `sets/` is listed with its labelled images, images without a label, and labels not used (bad JSON or no matching image). Tick the sets to run.
2. **Run all.** Every labelled image is read, parsed and compared with its label. Keep the screen on. Expect about 1 s per image on a phone (about 3 s on the emulator).
3. The result line shows at the top, then the full report, which is also saved as `reports/report_<time>.md`. **Copy** puts it on the clipboard.
4. Pull everything to the laptop (into git-ignored folders):

   ```powershell
   powershell -ExecutionPolicy Bypass -File tool\bills.ps1 pullset A
   powershell -ExecutionPolicy Bypass -File tool\bills.ps1 pullset B
   ```

**Reading the report.** One column per set; set A decides.

| Row | Meaning |
|---|---|
| Total correct | The parser's total equals the label's, to the paisa |
| Date correct | Same day (the time is ignored) |
| Merchant correct | At least 80% alike after dropping case, spaces and punctuation (OCR slips like "Reilance"), or one name holds the other ("Maskawala Cafe" for "Maskawala Cafe Pvt Ltd") |
| Tax lines found | Label tax lines found with the same amount and a matching name |
| Items read / on the bills | Items the parser returned, against items the labels list |
| Items with the right amount | Label items matched by a parsed item with the same amount. **This is the items % of the pass marks** |
| Sum check passes | items + tax − discount ± round-off came within ₹1 of the total |
| Average OCR time | Per image, on the device that ran it (emulator times say nothing about phones) |

**The result line** uses set A only:

- **Full version:** total ≥ 90%, date ≥ 85%, items ≥ 70%.
- **Reduced version** (total only; the user types the items): total ≥ 90%, items below 70%. Also when total and items pass but the date is below 85%.
- **Postpone to build 2009:** total below 90%.
- **Provisional** is added when set A has fewer than 10 bills.

**"What was missed"** lists, per bill, every wrong or missing value in words: the total or date read against the real one, items missed, items read that aren't on the bill, tax lines missed, and a failed sum check.

**Re-scoring on the laptop** without the phone (after a parser change, for example): `pullset` brings each set's `ocr/` folder, then

```bash
dart run tool/run_eval.dart A=bills/setA B=data/sets/B --out bills/reports/laptop.md
```

## 8. The coined. preview

**coined. preview** on the home screen opens coined.'s Home with sample transactions (from the design canvas "coined. · Split by items", plus some that match the owner's test bills). After a bill is read here, **Use in coined.** (bottom right of the result screen) joins the same flow.

1. **Scan:** the violet scan button › SCAN BILL › shutter (or Gallery, or Type). Or **+ Add transaction › Scan bill**, or a Recent activity row with an **Add bill** chip › Scan bill.
2. **Which payment?** One clear match (same amount ±₹1, within a day) is picked for you ("Found your payment · Not this"). Several: choose one, or None of these.
3. **Bill items:** fix the yellow fields, add or remove lines. The totals card says whether it matches what you paid; if not, a sheet asks what the difference was.
4. **Save, no split** or **Split by items** (pick a person, tap their items; Split by units; tap a charge to change how it's shared; Rest is mine; Save split).
5. The transaction shows the bill photo (tap to zoom), the items, the split, **Edit** and **Remove bill**. Tap a person to see what they owe and copy the request.

**Profile › Reset sample data** puts the samples back and deletes the bills and photos added. Everything stays in the app's `coined_preview/` folder. These are not real coined. transactions.

