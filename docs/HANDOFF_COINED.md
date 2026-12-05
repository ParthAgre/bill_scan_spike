# Handoff: "Scan bill" for coined.

What to take from `bill_scan_spike` into coined., and what coined. has to build around it. Written from the test app only: coined.'s code (`brokd`) was not read, so the data-model parts are a proposal to fit to coined.'s own schema.

Status when written (5 Dec 2026): Phases 1–3 built; set B (synthetic) measured; **the go/no-go waits on set A** (10+ of the owner's own bills). See `STATUS.md`.

## 1. What goes into coined.

| Take | From | Notes |
|---|---|---|
| The parser | `lib/parser/` (all files) | Pure Dart: no Flutter, no ML Kit imports. Copy as is, with `test/parser/` and its fixtures. |
| OCR wrapper | `lib/services/ocr_service.dart`, `lib/models/ocr_result.dart` | One `TextRecognizer(latin)` for the app's life; converts ML Kit's result to plain data so the parser never sees the plugin. |
| The review flow | `lib/coined_preview/` | **As a reference, not code to copy:** it uses stand-ins for coined.'s tokens, transactions and categories. Rebuild it with coined.'s `AppTheme`, `CoinedPageScaffold`, `coined_card`, `coined_segmented_control`, `coined_field` and Lucide icons. `bill_draft.dart` (editable bill + live sum check) and the matching in `ledger.dart` are pure Dart and can be copied. |
| **Not** | `lib/eval/`, `tool/`, `bills/`, `data/` | Test-app only. The Hugging Face dataset (set B) must never go into coined. (licence unspecified). |

**Dependencies:** `google_mlkit_text_recognition` and `google_mlkit_document_scanner`. coined. already has `image_picker` if it needs gallery import.

**Android:**
- **Keep rules:** the release build crashed without them (R8 stripped ML Kit internals). Copy the ML Kit, `mlkit_*`, datatransport and Firebase-components rules from `android/app/proguard-rules.pro`, and the `-dontwarn` lines for the Chinese/Devanagari/Japanese/Korean recognisers.
- **No INTERNET:** ML Kit's logging library adds `INTERNET` and `ACCESS_NETWORK_STATE`. If coined. has no INTERNET permission, remove both in the main manifest with `tools:node="remove"`, as this app does. Photos never leave the phone either way.
- **Size:** bundled model +12.8 MB per phone. The unbundled model (Play services downloads it) adds about +0.9 MB but needs a first-use download; the switch is in `android/app/build.gradle.kts` (`BILL_SCAN_OCR=unbundled`). The document scanner adds about 0.06 MB.
- **Speed:** 160–230 ms per bill on a OnePlus 11 and a vivo (Dimensity 7200). A low-end phone is not measured yet.

## 2. The flow in coined.

1. **Scan bill** (from the scan button or a transaction's detail) opens Google's document scanner. It auto-crops and flattens, and imports from the gallery too.
2. **OCR + parser** run on the phone (under ½ s).
3. **Review screen** (`review_bill_screen.dart`):
   - the bill photo (tap for full screen) beside what was read;
   - **every field editable**: merchant, amount paid, date, category, items (add, edit, remove), tax lines, discount, round-off;
   - fields the parser wasn't sure of are yellow, with the reason under them; editing a field clears its flag;
   - a **sum check that follows the edits**: "Adds up. Items ₹1,230.00 + tax ₹61.50 + round-off ₹0.50 = ₹1,292.00" or "Doesn't add up yet … (₹8.50 short). Fix an amount, or save anyway: the amount paid is what counts."
4. **Save to:** `NEW TRANSACTION` / `ADD TO EXISTING`.
   - **Add to existing** lists **likely matches** first: same amount within ₹1 and within 3 days of the bill's date, closest first, labelled "Likely match · Same amount, same day". Then the other transactions of the 30 days around the bill.
   - If a likely match exists, the screen **starts on Add to existing with it selected**, so a bill for a UPI payment coined. already logged isn't counted twice. Choosing New transaction then shows a warning.
   - **New transaction** needs a merchant, a date and an amount; its source is "Bill scan".
5. **Transaction detail** shows the bill, with **Edit bill**.
6. **Edit bill** opens the same review screen on the saved bill (items, tax lines, discount, round-off, the bill's total, with the live sum check), then saves it back; the card then says "Edited …". It also has **Remove bill** (deletes the photo and items; the transaction stays).
   - A transaction made **from** the bill (source "Bill scan"): its merchant, amount, date and category are the bill's, so they are edited there too.
   - A bill on a UPI/SMS transaction: only the bill changes; the payment's own amount, date and merchant never do.

### Why the sum check fails often, and why editing is the answer

On set B the parser's own sum check passed on only 24% of bills (31% with the 5 Dec parser fix, which waits on the owner's OK), while totals were right on 92%. The check is all-or-nothing: **one** missed item, one tax line read wrong or one OCR slip in a single amount fails the whole bill, and set B's generator also draws some amounts a row away from their labels. A wrong sum doesn't mean a wrong total.

So coined. should save the **amount paid** (right on 9 bills in 10) and treat the items as a draft the user can fix in seconds. The live sum check shows when they're done. Never block saving on the sum check.

## 3. Bills on transactions (requirement)

A transaction can carry **one or more bill images**. When the user opens a transaction, its bill is shown on the detail screen if there is one: a thumbnail (tap for full screen, pinch to zoom), the bill's total, its items and tax lines (collapsed: "Show items"), and when it was added. A transaction without a bill says so, and offers to scan one.

**Editing later:** a bill stays editable after it is saved (see §2, step 6). Keep the discount and round-off with the bill, not only items and taxes, or an edited bill can't add up again. Record when it was last edited.

**Ways a bill gets attached:**
- the review screen's "Add to existing" (above);
- "Add bill" on a transaction's detail screen: scan or pick, then the same review, already attached to that transaction;
- a new transaction saved from a bill.

**Storage (proposal):**
- **Images:** copy into coined.'s **app-private** storage (`getApplicationDocumentsDirectory()/bills/<txnId>_<n>.jpg`), never the gallery or shared storage. Write a new file rather than `File.copy`: the scanner's output is owner-only (0600) and `copy` keeps that mode. Consider downscaling to ~1600 px on the long side and JPEG quality ~80 (a phone photo is 1–12 MB; a readable bill needs far less). Make a small thumbnail for lists.
- **Table** (fit to coined.'s schema): `bill_attachments(id, transaction_id → transactions, image_path, thumb_path, bill_total_paise, discount_paise, round_off_paise, merchant_read, bill_date, items_json, taxes_json, parsed_json, created_at, edited_at)`. Amounts in paise (int), as coined.'s splits already do. `items_json`: `[{name, amount_paise, qty_milli?, rate_paise?}]`.
- **Delete** the files with the transaction, and when a bill is removed. Tell the user if a transaction they delete has a bill.
- **Backup/export:** decide whether bills are included (size), and say so in settings.
- **Different amounts:** the bill's total may differ from the transaction (tip, split, part payment). Keep both and show a note: "The bill says ₹x; this transaction is ₹y."

**Privacy:**
- Bills often carry a name, a phone number and card or UPI references (the owner's test screenshot shows both).
- Never upload them, and keep them out of analytics and crash reports.
- Exclude them from Android auto-backup unless the user opts in (`android:fullBackupContent` / `dataExtractionRules`).

**Later (not in the first version):** search transactions by item name ("Amul butter"), category suggestions from items, item-level splits (who had what), warranty or return reminders from a bill.

## 4. Open before building

- **Go/no-go:** set A (the owner's real bills) decides Full (items too) vs Reduced (total only) vs Postpone. A Reduced version still uses this flow, with the items section collapsed and optional.
- **Low-end phone speed**, and the unbundled model's first-use download time.
- **Screenshots of digital bills** (WhatsApp/Petpooja): with the 5 Dec parser fix (waiting on the owner's OK) the parser reads them, except the merchant (it sits below the app's title bar). Decide whether they are in scope; if so, add a rule for app title bars and web addresses.
- **Fonts and icons:** the preview uses the system font and Material icons; coined. uses Inter, Poppins and Lucide.
