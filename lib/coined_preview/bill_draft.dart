// Pure Dart. The bill as the user reviews it before it goes into a
// transaction: the parser's reading, every field editable, and a sum check
// that is worked out again after each edit.

import '../parser/bill_parser.dart';
import 'ledger.dart';

class DraftItem {
  DraftItem({required this.name, required this.amountPaise, this.unsure});

  String name;
  int amountPaise;

  /// The parser's reason for doubting this item; cleared when the user edits
  /// it.
  String? unsure;
}

class DraftTax {
  DraftTax({required this.label, required this.amountPaise});

  String label;
  int amountPaise;
}

/// How the bill adds up after the user's edits.
class DraftCheck {
  const DraftCheck({
    required this.itemsPaise,
    required this.taxPaise,
    required this.discountPaise,
    required this.roundOffPaise,
    required this.totalPaise,
    required this.taxIncluded,
    required this.differencePaise,
  });

  final int itemsPaise;
  final int taxPaise;
  final int discountPaise;
  final int roundOffPaise;
  final int? totalPaise;

  /// Tax is already inside the item prices (the bill adds up without it).
  final bool taxIncluded;

  /// total − computed; null without a total or items.
  final int? differencePaise;

  bool get ran => differencePaise != null;
  bool get passed => ran && differencePaise!.abs() <= sumTolerancePaise;
}

class BillDraft {
  BillDraft({
    this.merchant = '',
    this.date,
    this.totalPaise,
    List<DraftItem>? items,
    List<DraftTax>? taxes,
    this.discountPaise = 0,
    this.roundOffPaise = 0,
    Map<String, String>? unsure,
  }) : items = items ?? [],
       taxes = taxes ?? [],
       unsure = unsure ?? {};

  /// The parser's reading. Unsure fields keep the parser's reason in
  /// [unsure] (keys: merchant, date, total) until the user edits them.
  factory BillDraft.fromParsed(ParsedBill bill) {
    String? why(Field<Object?> f) =>
        f.sure ? null : (f.reasons.isEmpty ? 'not found' : f.reasons.first);
    final d = bill.date.value;
    return BillDraft(
      merchant: bill.merchant.value ?? '',
      date: d == null
          ? null
          : DateTime(d.year, d.month, d.day, d.hour ?? 0, d.minute ?? 0),
      totalPaise: bill.total.value,
      items: [
        for (final i in bill.items)
          DraftItem(
            name: i.name,
            amountPaise: i.amountPaise,
            unsure: i.sure ? null : i.reasons.first,
          ),
      ],
      taxes: [
        for (final t in bill.taxes)
          DraftTax(label: t.label, amountPaise: t.amountPaise),
      ],
      discountPaise: bill.discount.value ?? 0,
      roundOffPaise: bill.roundOff.value ?? 0,
      unsure: {
        if (why(bill.merchant) != null) 'merchant': why(bill.merchant)!,
        if (why(bill.date) != null) 'date': why(bill.date)!,
        if (why(bill.total) != null) 'total': why(bill.total)!,
        if (!bill.roundOff.sure && bill.roundOff.found)
          'roundOff': bill.roundOff.reasons.first,
      },
    );
  }

  /// A bill already on a transaction, opened again to edit. Merchant and
  /// date come from the transaction.
  factory BillDraft.fromAttachment(BillAttachment b, Txn txn) => BillDraft(
    merchant: txn.merchant,
    date: txn.at,
    totalPaise: b.totalPaise ?? txn.amountPaise,
    items: [
      for (final i in b.items)
        DraftItem(name: i.name, amountPaise: i.amountPaise),
    ],
    taxes: [
      for (final t in b.taxes)
        DraftTax(label: t.label, amountPaise: t.amountPaise),
    ],
    discountPaise: b.discountPaise,
    roundOffPaise: b.roundOffPaise,
  );

  String merchant;
  DateTime? date;
  int? totalPaise;
  final List<DraftItem> items;
  final List<DraftTax> taxes;
  int discountPaise;
  int roundOffPaise;
  final Map<String, String> unsure;

  int get itemsPaise => items.fold(0, (s, i) => s + i.amountPaise);
  int get taxPaise => taxes.fold(0, (s, t) => s + t.amountPaise);

  /// items + tax − discount + round-off against the total, trying tax added
  /// and tax already in the prices; the closer one wins.
  DraftCheck get check {
    final total = totalPaise;
    int? diff;
    var included = false;
    if (total != null && items.isNotEmpty) {
      final added =
          total - (itemsPaise + taxPaise - discountPaise + roundOffPaise);
      final inPrices = total - (itemsPaise - discountPaise + roundOffPaise);
      included = taxPaise > 0 && inPrices.abs() < added.abs();
      diff = included ? inPrices : added;
    }
    return DraftCheck(
      itemsPaise: itemsPaise,
      taxPaise: taxPaise,
      discountPaise: discountPaise,
      roundOffPaise: roundOffPaise,
      totalPaise: total,
      taxIncluded: included,
      differencePaise: diff,
    );
  }

  /// Ready to save: a merchant, a date and a total above zero.
  List<String> get missing => [
    if (merchant.trim().isEmpty) 'merchant',
    if (date == null) 'date',
    if (totalPaise == null || totalPaise! <= 0) 'amount',
  ];
}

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
