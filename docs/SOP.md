# SOP: bill_scan_spike

How to install the test app, read bills with it and record the results. Sections for Phase 2 (parser) and Phase 3 (accuracy test, Hugging Face sample) are added when those phases are built.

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

The `device/` folder is git-ignored, so bill photos are never committed.
