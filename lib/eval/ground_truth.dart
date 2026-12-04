// Pure Dart. The correct values of one bill, written by hand (set A) or
// converted from the Hugging Face labels (set B). Used only by the accuracy
// test; not part of the parser that goes to coined.
//
// File format (docs/ground_truth_template.json): amounts are strings in
// rupees with two decimals ("552.00"), the date is "YYYY-MM-DD", and a field
// that the bill doesn't print is null (or left out).

import '../parser/bill_parser.dart';

class TruthItem {
  const TruthItem({
    required this.name,
    required this.amountPaise,
    this.quantityMilli,
    this.ratePaise,
  });

  final String name;
  final int amountPaise;
  final int? quantityMilli;
  final int? ratePaise;

  factory TruthItem.fromJson(Map<String, dynamic> j) => TruthItem(
    name: (j['name'] as String?) ?? '',
    amountPaise: parsePaise(j['amount'])!,
    quantityMilli: parseMilli(j['qty']),
    ratePaise: parsePaise(j['rate']),
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'qty': quantityMilli == null ? null : formatMilli(quantityMilli!),
    'rate': ratePaise == null ? null : formatPaise(ratePaise!),
    'amount': formatPaise(amountPaise),
  };
}

class TruthTax {
  const TruthTax({required this.label, required this.amountPaise});

  /// CGST, SGST, IGST, UTGST, GST, VAT, Cess, Service charge…
  final String label;
  final int amountPaise;

  factory TruthTax.fromJson(Map<String, dynamic> j) => TruthTax(
    label: j['label'] as String,
    amountPaise: parsePaise(j['amount'])!,
  );

  Map<String, dynamic> toJson() => {
    'label': label,
    'amount': formatPaise(amountPaise),
  };
}

class GroundTruth {
  const GroundTruth({
    required this.id,
    this.merchant,
    this.date,
    this.totalPaise,
    this.items = const [],
    this.taxes = const [],
    this.discountPaise,
    this.roundOffPaise,
    this.notes,
  });

  /// The file name without extension; photos `<id>.jpg` / `<id>.scan.jpg`.
  final String id;
  final String? merchant;
  final BillDate? date;
  final int? totalPaise;
  final List<TruthItem> items;
  final List<TruthTax> taxes;
  final int? discountPaise;

  /// Signed: "-0.80" for a round-off that lowers the total.
  final int? roundOffPaise;
  final String? notes;

  factory GroundTruth.fromJson(String id, Map<String, dynamic> j) =>
      GroundTruth(
        id: id,
        merchant: _text(j['merchant']),
        date: parseIsoDate(j['date']),
        totalPaise: parsePaise(j['total']),
        items: [
          for (final i in (j['items'] as List?) ?? const [])
            TruthItem.fromJson(i as Map<String, dynamic>),
        ],
        taxes: [
          for (final t in (j['taxes'] as List?) ?? const [])
            TruthTax.fromJson(t as Map<String, dynamic>),
        ],
        discountPaise: parsePaise(j['discount']),
        roundOffPaise: parsePaise(j['round_off']),
        notes: _text(j['notes']),
      );

  Map<String, dynamic> toJson() => {
    'merchant': merchant,
    'date': date?.isoDate,
    'total': totalPaise == null ? null : formatPaise(totalPaise!),
    'items': [for (final i in items) i.toJson()],
    'taxes': [for (final t in taxes) t.toJson()],
    'discount': discountPaise == null ? null : formatPaise(discountPaise!),
    'round_off': roundOffPaise == null ? null : formatPaise(roundOffPaise!),
    'notes': notes,
  };

  /// A first draft from what the parser read, for the owner to correct by
  /// hand. Never use a draft as a label without checking every field.
  factory GroundTruth.draftFrom(String id, ParsedBill bill) => GroundTruth(
    id: id,
    merchant: bill.merchant.value,
    date: bill.date.value,
    totalPaise: bill.total.value,
    items: [
      for (final i in bill.items)
        TruthItem(
          name: i.name,
          amountPaise: i.amountPaise,
          quantityMilli: i.quantityMilli,
          ratePaise: i.ratePaise,
        ),
    ],
    taxes: [
      for (final t in bill.taxes)
        TruthTax(label: t.label, amountPaise: t.amountPaise),
    ],
    discountPaise: bill.discount.value,
    roundOffPaise: bill.roundOff.value,
    notes:
        'DRAFT from the parser: check every field against the paper bill, '
        'then save as <id>.json and delete this note.',
  );
}

String? _text(Object? v) {
  final s = (v as String?)?.trim();
  return s == null || s.isEmpty ? null : s;
}

final _amount = RegExp(r'^\s*([-−])?\s*(\d+)(?:\.(\d{1,2}))?\s*$');

/// "552.00" / "552" / "-0.80" → paise. A JSON number is accepted too (label
/// files written by other tools). Null for null or "".
int? parsePaise(Object? v) {
  if (v == null) return null;
  if (v is int) return v * 100;
  if (v is double) return (v * 100).round();
  final s = (v as String).replaceAll(',', '');
  if (s.trim().isEmpty) return null;
  final m = _amount.firstMatch(s);
  if (m == null) throw FormatException('Not an amount: "$v"');
  final paise =
      int.parse(m.group(2)!) * 100 +
      int.parse((m.group(3) ?? '0').padRight(2, '0'));
  return m.group(1) == null ? paise : -paise;
}

/// "2" / "1.250" → × 1000.
int? parseMilli(Object? v) {
  if (v == null) return null;
  if (v is int) return v * 1000;
  if (v is double) return (v * 1000).round();
  final s = (v as String).trim();
  if (s.isEmpty) return null;
  final m = RegExp(r'^(\d+)(?:\.(\d{1,3}))?$').firstMatch(s);
  if (m == null) throw FormatException('Not a quantity: "$v"');
  return int.parse(m.group(1)!) * 1000 +
      int.parse((m.group(2) ?? '0').padRight(3, '0'));
}

String formatMilli(int m) {
  final frac = (m % 1000)
      .toString()
      .padLeft(3, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  return frac.isEmpty ? '${m ~/ 1000}' : '${m ~/ 1000}.$frac';
}

/// "2026-12-02" → BillDate. Null for null or "".
BillDate? parseIsoDate(Object? v) {
  final s = (v as String?)?.trim();
  if (s == null || s.isEmpty) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
  if (m == null) throw FormatException('Date must be YYYY-MM-DD: "$v"');
  return BillDate(
    int.parse(m.group(1)!),
    int.parse(m.group(2)!),
    int.parse(m.group(3)!),
  );
}
