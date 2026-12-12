# Handoff: "Scan bill" for coined.

What to take from `bill_scan_spike` into coined., and what coined. has to build around it. Written from the test app only: coined.'s code (`brokd`) was not read, so the data-model parts are a proposal to fit to coined.'s own schema.

Status when written (5 Dec 2026): Phases 1–3 built; set B (synthetic) measured; **the go/no-go waits on set A** (10+ of the owner's own bills). See `STATUS.md`.

## 1. What goes into coined.

| Take | From | Notes |
|---|---|---|
| The parser | `lib/parser/` (all files) | Pure Dart: no Flutter, no ML Kit imports. Copy as is, with `test/parser/` and its fixtures. |
| OCR wrapper | `lib/services/ocr_service.dart`, `lib/models/ocr_result.dart` | One `TextRecognizer(latin)` for the app's life; converts ML Kit's result to plain data so the parser never sees the plugin. |
| The bill and split flow | `lib/coined_preview/` | **As a reference, not code to copy:** it uses stand-ins for coined.'s tokens, transactions and categories. Rebuild it with coined.'s `AppTheme`, `CoinedPageScaffold`, `coined_card`, `coined_segmented_control`, `coined_field` and Lucide icons. `split_math.dart`, `bill_draft.dart` (the parser's reading → items and charges) and the matching in `ledger.dart` are pure Dart and can be copied. |
| **Not** | `lib/eval/`, `tool/`, `bills/`, `data/` | Test-app only. The Hugging Face dataset (set B) must never go into coined. (licence unspecified). |

**Dependencies:** `google_mlkit_text_recognition` and `google_mlkit_document_scanner`. coined. already has `image_picker` if it needs gallery import.

**Android:**
- **Keep rules:** the release build crashed without them (R8 stripped ML Kit internals). Copy the ML Kit, `mlkit_*`, datatransport and Firebase-components rules from `android/app/proguard-rules.pro`, and the `-dontwarn` lines for the Chinese/Devanagari/Japanese/Korean recognisers.
- **No INTERNET:** ML Kit's logging library adds `INTERNET` and `ACCESS_NETWORK_STATE`. If coined. has no INTERNET permission, remove both in the main manifest with `tools:node="remove"`, as this app does. Photos never leave the phone either way.
- **Size:** bundled model +12.8 MB per phone. The unbundled model (Play services downloads it) adds about +0.9 MB but needs a first-use download; the switch is in `android/app/build.gradle.kts` (`BILL_SCAN_OCR=unbundled`). The document scanner adds about 0.06 MB.
- **Speed:** 160–230 ms per bill on a OnePlus 11 and a vivo (Dimensity 7200). A low-end phone is not measured yet.

## 2. The flow in coined.

Built in `lib/coined_preview/` from the owner's design canvas **"coined. · Split by items"** (claude.ai, 7–8 Dec 2026), with one change the owner chose: the **bill photo is kept** with the transaction (the canvas said "photo not kept").

**Two ways in, from Home:**
- **A. The scan button** opens the scanner with a **PAY QR / SCAN BILL** switch. Bill mode: shutter (Google's document scanner), Gallery, Type items. **+ Add transaction** has the same "Have the bill? Scan bill / Type items" card above the manual form.
- **B. Recent activity:** a debit with no bill shows an **Add bill** chip (only Food, Groceries, Shopping; long-press stops it for that merchant). The transaction then shows an **Add the bill** card: Scan bill / Type items / gallery.

**After reading** (OCR + parser on the phone, under ½ s):
1. **Which payment?** Payments within 3 days and an amount within ₹20 or 2%, that have no bill yet, are candidates.
   - **Exactly one, and it is clear** (same amount ±₹1, within a day): the bill goes to it without asking; Bill items says "Found your payment … · Not this", and the saved transaction shows **Undo**.
   - **More than one:** "Bill read · Which payment is this bill for?", best first ("Same amount and shop"), plus **None of these** (a new transaction).
   - **None:** a new transaction (source "Bill scan").
2. **Bill items** (`bill_items_screen.dart`): ITEM / QTY / AMOUNT rows, all editable; fields the phone wasn't sure of in yellow ("2 fields to check"); TAX & CHARGES with + Discount / Packaging / Delivery / Tip / Round-off; tax lines can be marked "already in the item prices". The totals card says **"Matches the ₹2,148 you paid"** or how far off it is. A new transaction also asks shop, amount paid, date and category.
3. **Bill ≠ payment** (more than ₹1 off): a sheet, nothing pre-picked, Continue waits for a choice: *a tip I added* (Tip line, only you pay), *extra charges, share them* (Other charges, in proportion), *an amount on the bill is wrong* (back to fix). Less paid: *a discount at the counter*. Within ₹1, a Round-off line is added silently.
4. **Save, no split** or **Split by items**. Splitting is optional, never required.
5. **The transaction** (`txn_screen.dart`): the toast ("Bill added to your ₹2,148 UPI payment · Undo"), "All yours · counts toward Groceries" or "Your share ₹396", the **bill photo** (tap to zoom), the items (first 6, "Show all"), charges, total, "GST is included in the item prices" when so. **Edit** reopens Bill items; **Remove bill** asks first and names what goes ("The ₹2,148 payment stays").
6. **Split by items** (`split_screen.dart`, split form v3, 12 Dec 2026): **everything starts as yours**; each plain item has a row of name chips (tap to add or remove; two or three names share it equally), each quantity item a − / + row per person (+ off once all units are out); a note under each item ("Yours", "Riya's", "Shared ÷ 3 · ₹60 each", "No one yet. Tap a name." or "1 of 3 still to give out" in amber with an amber ring); WHO'S IN pills with a dashed + Add (tap a pill to take someone off); a "Tax & charges · ₹126" row whose **Change ›** sets each charge **in proportion** (default), **equally** or **only me**. The pinned bar shows each person's total (zero greyed) and a status line; **Save split** stays off until every item and unit has someone **and someone else** has a share. EVEN / EXACT are not built here (coined. has them).
7. **A person** (`person_screen.dart`): what they owe, their items per split, the request message (copied to share from your own apps; nothing goes through a server), Settle all. Once someone has paid back, that split's items and assignments **lock**.

**Split maths** (`split_math.dart`, pure Dart, whole paise, the v3 spec): a plain item ÷ the people on it; a quantity item by units (k of q pays k/q); leftover paise go one at a time, **payer first, then people in order**. Charges: proportional by item subtotal with **largest remainder**, equal across the people who had something, or all to the payer; while items have no one, their part of proportional charges is held back. Once all is assigned, any difference to the **amount paid** goes to the payer, so the shares add up to it exactly. Checked against the canvas: Riya ₹506, Kabir ₹484, you ₹396 on the ₹1,386 Chai Kona Café bill; all yours = ₹1,386 with Save off; ₹1,001 ÷ 3 = 333.67 + 333.67 + 333.66; a 2-of-3 quantity and an item with no one block Save; a negative discount.

**Header and nav rule (canvas):** back, title, avatar on every pushed screen; the nav bar on destinations (Home, a transaction, a person), hidden in flows you finish (items, split, match).

**New design-system tokens (canvas, 8 Dec):** warning-soft #FFF6DA, warning-text #6B4E00, success-soft #E2F4EC, success-text #1F7A56, violet-text #5E4FB0, rose-text #C24E63.

### Why the sum check fails often, and why editing is the answer

On set B the parser's own sum check passed on only 24% of bills (31% with the 5 Dec parser fix), while totals were right on 92%. The check is all-or-nothing: **one** missed item, one tax line read wrong or one OCR slip in a single amount fails the whole bill, and set B's generator also draws some amounts a row away from their labels. A wrong sum doesn't mean a wrong total.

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
- **Tables** (the canvas's data model, beside today's split tables): `transaction_items(id, transaction_id, position, name, quantity, unit_price_paise?, amount_paise, source scan/manual)`; `transaction_charges(id, transaction_id, kind cgst/sgst/igst/service/packaging/delivery/discount/round_off/tip/other, label, amount_paise signed, share_rule proportional/equal/payer, included_in_prices)`; `item_assignments(id, item_id, person_id null = you, units)`; `splits.basis` even/exact/items. Shares are still written to `split_shares`, so paybacks, the matcher, Request and Person work unchanged. For the photo: `bill_photos(id, transaction_id, image_path, thumb_path, read_at, edited_at)`. Amounts in paise (int).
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
- **Screenshots of digital bills** (WhatsApp/Petpooja): with the 5 Dec parser fix the parser reads them (tax rows are checked as base × rate), except the merchant (it sits below the app's title bar). Decide whether they are in scope; if so, add a rule for app title bars and web addresses.
- **Fonts and icons:** the preview uses the system font and Material icons; coined. uses Inter, Poppins and Lucide.
