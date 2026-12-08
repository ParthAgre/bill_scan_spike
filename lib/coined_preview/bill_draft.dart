// Pure Dart. The parser's reading turned into what coined. keeps on a
// transaction (items with quantities, tax and charge lines), plus the money
// helpers the screens share.

import '../parser/bill_parser.dart';
import 'ledger.dart';

/// A bill as read from a photo, before it is saved: the bill itself, and the
/// header fields a new transaction needs.
class ReadBill {
  ReadBill({
    required this.bill,
    this.merchant = '',
    this.date,
    this.totalPaise,
    Map<String, String>? unsure,
  }) : unsure = unsure ?? {};

  /// The parser's reading. Unsure lines keep the parser's reason; header
  /// fields keep theirs in [unsure] (merchant, date, total).
  factory ReadBill.fromParsed(
    ParsedBill p, {
    String? imagePath,
    DateTime? now,
  }) {
    String? why(Field<Object?> f) =>
        f.sure ? null : (f.reasons.isEmpty ? 'not found' : f.reasons.first);
    final d = p.date.value;
    final bill = TxnBill(
      imagePath: imagePath,
      readAt: now ?? DateTime.now(),
      items: [
        for (final i in p.items)
          TxnItem(
            name: i.name,
            amountPaise: i.amountPaise,
            qty: _wholeQty(i.quantityMilli),
            unsure: i.sure ? null : i.reasons.first,
          ),
      ],
      charges: [
        for (final t in p.taxes)
          TxnCharge(
            label: t.rateBasisPoints == null
                ? t.label
                : '${t.label} ${_percent(t.rateBasisPoints!)}',
            amountPaise: t.amountPaise,
            unsure: t.sure ? null : t.reasons.first,
          ),
        if (p.discount.found && p.discount.value != 0)
          TxnCharge(
            label: 'Discount',
            amountPaise: -p.discount.value!.abs(),
            unsure: why(p.discount),
          ),
        if (p.roundOff.found && p.roundOff.value != 0)
          TxnCharge(
            label: 'Round-off',
            amountPaise: p.roundOff.value!,
            unsure: why(p.roundOff),
          ),
      ],
    );
    final total = p.total.value;
    markIncludedTax(bill, total);
    return ReadBill(
      bill: bill,
      merchant: p.merchant.value ?? '',
      date: d == null
          ? null
          : DateTime(d.year, d.month, d.day, d.hour ?? 0, d.minute ?? 0),
      totalPaise: total,
      unsure: {
        if (why(p.merchant) != null) 'merchant': why(p.merchant)!,
        if (why(p.date) != null) 'date': why(p.date)!,
        if (why(p.total) != null) 'total': why(p.total)!,
      },
    );
  }

  final TxnBill bill;
  String merchant;
  DateTime? date;

  /// The total printed on the bill.
  int? totalPaise;
  final Map<String, String> unsure;
}

/// Tax lines already inside the item prices (common on supermarket bills):
/// when the items alone come closer to [totalPaise] than items + tax, the
/// tax lines are marked included, so they are shown but not added.
void markIncludedTax(TxnBill bill, int? totalPaise) {
  if (totalPaise == null || bill.items.isEmpty) return;
  bool isTax(TxnCharge c) =>
      RegExp(r'gst|vat|cess|tax', caseSensitive: false).hasMatch(c.label);
  final taxes = bill.charges.where(isTax).toList();
  if (taxes.isEmpty) return;
  for (final c in taxes) {
    c.included = false;
  }
  final added = (totalPaise - bill.totalPaise).abs();
  final taxPaise = taxes.fold(0, (s, c) => s + c.amountPaise);
  final inPrices = (totalPaise - (bill.totalPaise - taxPaise)).abs();
  if (inPrices < added) {
    for (final c in taxes) {
      c.included = true;
    }
  }
}

int _wholeQty(int? milli) {
  if (milli == null || milli <= 0 || milli % 1000 != 0) return 1;
  final q = milli ~/ 1000;
  return q > 99 ? 1 : q;
}

String _percent(int bp) {
  final whole = bp ~/ 100, frac = bp % 100;
  if (frac == 0) return '$whole%';
  final f = frac % 10 == 0 ? '${frac ~/ 10}' : frac.toString().padLeft(2, '0');
  return '$whole.$f%';
}

/// Within ₹1, a bill and a payment count as the same amount (round-off).
const sumTolerancePaise = 100;

/// "1,292.50" or "₹1,292" style input to paise. Accepts commas, a ₹ or Rs
/// prefix and up to two decimals; null if it isn't an amount.
int? parseRupees(String text) {
  final t = text.replaceAll(RegExp(r'[₹,\s]|Rs\.?', caseSensitive: false), '');
  final m = RegExp(r'^(-?)(\d{1,9})(?:\.(\d{1,2}))?$').firstMatch(t);
  if (m == null) return null;
  final paise =
      int.parse(m.group(2)!) * 100 +
      int.parse((m.group(3) ?? '0').padRight(2, '0'));
  return m.group(1) == '-' ? -paise : paise;
}

/// Indian grouping: 120603350 → "₹12,06,033.50"; whole rupees drop ".00"
/// unless [decimals] is set.
String formatRupees(int paise, {bool decimals = false, bool sign = false}) {
  final neg = paise < 0;
  final abs = paise.abs();
  final rupees = (abs ~/ 100).toString();
  final p = abs % 100;
  String grouped;
  if (rupees.length <= 3) {
    grouped = rupees;
  } else {
    final head = rupees.substring(0, rupees.length - 3);
    final tail = rupees.substring(rupees.length - 3);
    final parts = <String>[];
    for (var i = head.length; i > 0; i -= 2) {
      parts.insert(0, head.substring(i - 2 < 0 ? 0 : i - 2, i));
    }
    grouped = '${parts.join(',')},$tail';
  }
  final frac = (decimals || p != 0) ? '.${p.toString().padLeft(2, '0')}' : '';
  final prefix = neg ? '−' : (sign ? '+' : '');
  return '$prefix₹$grouped$frac';
}

/// An amount for a text field: "1292.50", "-0.80", "1292".
String plainRupees(int paise) {
  final r = paise.abs() ~/ 100;
  final p = paise.abs() % 100;
  final s = p == 0 ? '$r' : '$r.${p.toString().padLeft(2, '0')}';
  return paise < 0 ? '-$s' : s;
}
