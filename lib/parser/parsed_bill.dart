// Pure Dart. The parser's output. Amounts are integer paise.

import 'amounts.dart';
import 'dates.dart';

/// A parsed value with a sure/unsure flag. [reasons] says why it is unsure;
/// a field without a value is unsure too ("not found").
class Field<T> {
  const Field(this.value, [this.reasons = const []]);
  Field.missing(String reason) : value = null, reasons = [reason];

  final T? value;
  final List<String> reasons;

  bool get found => value != null;
  bool get sure => value != null && reasons.isEmpty;

  Field<T> unsure(String reason) => Field(value, [...reasons, reason]);

  Map<String, dynamic> toJson(Object? Function(T) encode) => {
    'value': value == null ? null : encode(value as T),
    'sure': sure,
    if (reasons.isNotEmpty) 'reasons': reasons,
  };
}

class BillItem {
  BillItem({
    required this.name,
    required this.amountPaise,
    this.quantityMilli,
    this.ratePaise,
    List<String>? reasons,
    List<String>? notes,
  }) : reasons = reasons ?? [],
       notes = notes ?? [];

  String name;
  final int amountPaise;

  /// Quantity × 1000 ("1.5" kg → 1500), if printed.
  final int? quantityMilli;

  /// Rate (unit price) in paise, if printed.
  final int? ratePaise;

  /// Why the item is unsure; empty when sure.
  final List<String> reasons;

  /// Remarks that don't make it unsure (e.g. a name joined from two lines).
  final List<String> notes;

  bool get sure => reasons.isEmpty;

  Map<String, dynamic> toJson() => {
    'name': name,
    'amount': formatPaise(amountPaise),
    if (quantityMilli != null) 'qty': _milli(quantityMilli!),
    if (ratePaise != null) 'rate': formatPaise(ratePaise!),
    'sure': sure,
    if (reasons.isNotEmpty) 'reasons': reasons,
    if (notes.isNotEmpty) 'notes': notes,
  };
}

String _milli(int m) {
  final whole = m ~/ 1000;
  final frac = (m % 1000)
      .toString()
      .padLeft(3, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  return frac.isEmpty ? '$whole' : '$whole.$frac';
}

class TaxLine {
  const TaxLine({
    required this.label,
    required this.amountPaise,
    this.rateBasisPoints,
    this.reasons = const [],
  });

  /// CGST, SGST, IGST, UTGST, GST, VAT, Cess, Service charge, Service tax.
  final String label;
  final int amountPaise;

  /// Rate × 100 (2.5% → 250), if printed.
  final int? rateBasisPoints;
  final List<String> reasons;

  bool get sure => reasons.isEmpty;

  Map<String, dynamic> toJson() => {
    'label': label,
    'amount': formatPaise(amountPaise),
    if (rateBasisPoints != null)
      'rate':
          '${rateBasisPoints! ~/ 100}.${(rateBasisPoints! % 100).toString().padLeft(2, '0')}%',
    'sure': sure,
    if (reasons.isNotEmpty) 'reasons': reasons,
  };
}

/// How tax relates to the item amounts.
enum TaxMode {
  /// total = items + tax − discount ± round-off.
  added,

  /// total = items − discount ± round-off; tax is already inside the item
  /// prices (common on retail bills: "GST included").
  included,
}

class SumCheck {
  const SumCheck({
    required this.itemsPaise,
    required this.taxPaise,
    required this.discountPaise,
    required this.roundOffPaise,
    required this.totalPaise,
    this.mode,
    this.differencePaise,
    this.note,
    this.discountInPrices = false,
  });

  /// The discount was already taken off the item prices, so it wasn't
  /// subtracted again.
  final bool discountInPrices;

  final int? itemsPaise;
  final int taxPaise;
  final int discountPaise;
  final int roundOffPaise;
  final int? totalPaise;

  /// The arrangement that came closest; null when the check couldn't run.
  final TaxMode? mode;

  /// total − computed, in paise; null when the check couldn't run.
  final int? differencePaise;

  /// Why the check couldn't run, or a remark.
  final String? note;

  bool get ran => differencePaise != null;
  bool get passed => ran && differencePaise!.abs() <= sumTolerancePaise;

  Map<String, dynamic> toJson() => {
    'items': itemsPaise == null ? null : formatPaise(itemsPaise!),
    'tax': formatPaise(taxPaise),
    'discount': formatPaise(discountPaise),
    'roundOff': formatPaise(roundOffPaise),
    'total': totalPaise == null ? null : formatPaise(totalPaise!),
    'mode': mode?.name,
    if (discountInPrices) 'discountInPrices': true,
    'difference': differencePaise == null
        ? null
        : formatPaise(differencePaise!),
    'passed': ran ? passed : null,
    if (note != null) 'note': note,
  };
}

/// The sum check passes within this many paise (₹1, for rounding).
const sumTolerancePaise = 100;

class ParsedBill {
  const ParsedBill({
    required this.merchant,
    required this.date,
    required this.items,
    required this.taxes,
    required this.discount,
    required this.roundOff,
    required this.subtotal,
    required this.total,
    required this.sumCheck,
    this.itemReasons = const [],
  });

  final Field<String> merchant;
  final Field<BillDate> date;
  final List<BillItem> items;

  /// Why the item list as a whole is unsure (e.g. the sum check failed).
  final List<String> itemReasons;
  final List<TaxLine> taxes;

  /// Discount as a positive amount.
  final Field<int> discount;

  /// Round-off, signed (−80 = "−0.80").
  final Field<int> roundOff;
  final Field<int> subtotal;
  final Field<int> total;
  final SumCheck sumCheck;

  int get taxPaise => taxes.fold(0, (s, t) => s + t.amountPaise);

  Map<String, dynamic> toJson() => {
    'merchant': merchant.toJson((v) => v),
    'date': date.toJson((v) => v.toString()),
    'items': [for (final i in items) i.toJson()],
    if (itemReasons.isNotEmpty) 'itemReasons': itemReasons,
    'taxes': [for (final t in taxes) t.toJson()],
    'discount': discount.toJson(formatPaise),
    'roundOff': roundOff.toJson(formatPaise),
    'subtotal': subtotal.toJson(formatPaise),
    'total': total.toJson(formatPaise),
    'sumCheck': sumCheck.toJson(),
  };
}
