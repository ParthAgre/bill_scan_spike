import 'package:flutter/material.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:image_picker/image_picker.dart';

import '../parser/bill_parser.dart';
import '../screens/parsed_view.dart';
import '../services/ocr_service.dart';
import 'bill_draft.dart';
import 'bill_items_screen.dart';
import 'coined_ui.dart';
import 'ledger.dart';
import 'ledger_store.dart';
import 'match_screen.dart';

// The flow after a bill is read (design "coined. · Split by items", row 2):
// one clear payment → the bill goes to it (with Undo); several that could
// fit → "Which payment?"; none → a new transaction. Every way through checks
// the items first.

/// Opens Google's document scanner (camera, auto-crop, gallery import) and
/// returns the page, or null if the user backed out.
Future<String?> scanBillImage() async {
  final scanner = DocumentScanner(
    options: DocumentScannerOptions(
      documentFormats: {DocumentFormat.jpeg},
      pageLimit: 1,
      mode: ScannerMode.full,
      isGalleryImport: true,
    ),
  );
  try {
    final images = (await scanner.scanDocument()).images;
    return images == null || images.isEmpty ? null : images.first;
  } catch (_) {
    return null; // cancelled
  } finally {
    await scanner.close();
  }
}

Future<String?> pickBillImage() async =>
    (await ImagePicker().pickImage(source: ImageSource.gallery))?.path;

/// Reads [imagePath] on the phone (OCR, then the parser), showing "Reading
/// the bill" meanwhile.
Future<ReadBill?> readBill(BuildContext context, String imagePath) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(
      child: CoinedCard(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            SizedBox(width: 14),
            Text('Reading the bill…', style: CoinedText.subheading),
          ],
        ),
      ),
    ),
  );
  try {
    final ocr = await OcrService.instance.recognize(imagePath);
    return ReadBill.fromParsed(
      parseBill(billLinesOf(ocr)),
      imagePath: imagePath,
    );
  } catch (_) {
    return null;
  } finally {
    if (context.mounted) Navigator.of(context).pop();
  }
}

/// After a bill is read with no transaction chosen yet.
Future<void> routeReadBill(BuildContext context, ReadBill read) async {
  final txns = await LedgerStore.instance.load();
  final matches = read.totalPaise == null
      ? <TxnMatch>[]
      : findMatches(
          txns,
          amountPaise: read.totalPaise!,
          date: read.date ?? DateTime.now(),
          merchant: read.merchant,
        );
  if (!context.mounted) return;
  final clear = clearMatch(matches);
  final Widget next = clear != null
      ? BillItemsScreen(read: read, txn: clear.txn, autoMatched: true)
      : matches.isNotEmpty
      ? MatchScreen(read: read, matches: matches)
      : BillItemsScreen(read: read);
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => next));
}

/// Scan (or pick) a bill and take it through the flow. With [txn], the bill
/// is for that payment ("Add the bill").
Future<void> scanAndRoute(
  BuildContext context, {
  Txn? txn,
  bool gallery = false,
}) async {
  final path = gallery ? await pickBillImage() : await scanBillImage();
  if (path == null || !context.mounted) return;
  final read = await readBill(context, path);
  if (!context.mounted) return;
  if (read == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Couldn\'t read that photo. Try again.')),
    );
    return;
  }
  if (txn != null) {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BillItemsScreen(read: read, txn: txn),
      ),
    );
  } else {
    await routeReadBill(context, read);
  }
}

/// Type items by hand: for [txn], or for a new transaction.
Future<void> typeItems(BuildContext context, {Txn? txn}) =>
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BillItemsScreen(
          read: ReadBill(bill: TxnBill(readAt: DateTime.now())),
          txn: txn,
          typed: true,
        ),
      ),
    );

/// The scanner from the nav bar's scan button: PAY QR / SCAN BILL.
class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  bool _bill = true;

  Widget _mode(String label, bool on, VoidCallback tap) => Expanded(
    child: Semantics(
      selected: on,
      button: true,
      child: GestureDetector(
        onTap: tap,
        child: Container(
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? CoinedColors.white : null,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: on ? CoinedColors.violetText : CoinedColors.white,
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CoinedColors.violet,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 64, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(
                      Icons.close_rounded,
                      color: CoinedColors.white,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0x2EFFFFFF),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        children: [
                          _mode(
                            'PAY QR',
                            !_bill,
                            () => setState(() => _bill = false),
                          ),
                          const SizedBox(width: 4),
                          _mode(
                            'SCAN BILL',
                            _bill,
                            () => setState(() => _bill = true),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _bill ? _billMode() : _qrMode()),
          ],
        ),
      ),
    );
  }

  Widget _qrMode() => Column(
    children: [
      const Spacer(),
      Container(
        width: 250,
        height: 250,
        decoration: BoxDecoration(
          color: CoinedColors.white,
          borderRadius: BorderRadius.circular(28),
        ),
        child: const Icon(
          Icons.qr_code_2_rounded,
          size: 120,
          color: CoinedColors.lilac,
        ),
      ),
      const Spacer(),
      _sheet(
        'Scan QR to pay',
        'Google Pay · PhonePe · Paytm · UPI. Not part of this test app.',
        null,
      ),
    ],
  );

  Widget _billMode() => Column(
    children: [
      const Spacer(),
      Container(
        width: 244,
        height: 300,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: CoinedColors.coinYellow, width: 3),
        ),
        child: const Icon(
          Icons.receipt_long_rounded,
          size: 96,
          color: Color(0x80FFFFFF),
        ),
      ),
      const SizedBox(height: 16),
      const Text(
        'Lay it flat · good light · whole bill in the frame',
        style: TextStyle(
          color: CoinedColors.white,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 20),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _side(
            Icons.photo_library_outlined,
            'GALLERY',
            () => scanAndRoute(context, gallery: true),
          ),
          const SizedBox(width: 32),
          Semantics(
            button: true,
            label: 'Take a photo of the bill',
            child: GestureDetector(
              onTap: () => scanAndRoute(context),
              child: Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: CoinedColors.white,
                  boxShadow: [
                    BoxShadow(color: Color(0x59FFFFFF), spreadRadius: 5),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 32),
          _side(Icons.edit_note_rounded, 'TYPE', () => typeItems(context)),
        ],
      ),
      const Spacer(),
      _sheet(
        'Scan a bill',
        'Read on your phone. The photo stays on your phone with the '
            'transaction, never uploaded.',
        TextButton(
          onPressed: () => typeItems(context),
          child: const Text(
            'Type items instead',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: CoinedColors.violetText,
            ),
          ),
        ),
      ),
    ],
  );

  Widget _side(IconData icon, String label, VoidCallback onTap) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: SizedBox(
      width: 64,
      height: 64,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: CoinedColors.white),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: CoinedColors.white,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _sheet(String title, String text, Widget? action) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(24, 14, 24, 16),
    decoration: const BoxDecoration(
      color: Color(0xFFF5F2FA),
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    child: Column(
      children: [
        Container(
          width: 56,
          height: 4,
          margin: const EdgeInsets.only(bottom: 18),
          decoration: BoxDecoration(
            color: CoinedColors.inkSoft,
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        Text(title, style: CoinedText.title.copyWith(color: CoinedColors.navy)),
        const SizedBox(height: 6),
        Text(text, textAlign: TextAlign.center, style: CoinedText.bodySoft),
        ?action,
      ],
    ),
  );
}
