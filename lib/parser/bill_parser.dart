// Pure Dart. Turns recognised lines into a ParsedBill.
//
// Rules are tuned on the owner's own bills (set A) only, never on the
// Hugging Face test set (set B), which has no licence.

import 'amounts.dart';
import 'bill_line.dart';
import 'dates.dart';
import 'parsed_bill.dart';
import 'rows.dart';

export 'amounts.dart' show formatPaise;
export 'bill_line.dart';
export 'dates.dart' show BillDate;
export 'parsed_bill.dart';
export 'rows.dart' show BillRow, groupRows;

/// A line below this OCR confidence makes the field read from it unsure.
const lowConfidence = 0.5;

/// How many rows from the top can hold the merchant's name.
const _merchantRows = 6;

// ---------------------------------------------------------------- keywords

final _grandTotal = RegExp(r'grand\s*-?\s*tota[l1]', caseSensitive: false);
final _netAmount = RegExp(
  r'\bnet\s*(amount|amt|payable|total|bill)\b',
  caseSensitive: false,
);
final _payable = RegExp(
  r'(amount|amt)\s*payable|total\s*payable|payable\s*(amount|amt)|\bto\s*pay\b|'
  r'bill\s*(amount|amt|total)|invoice\s*(total|amount|value)|'
  r'total\s*(amount|amt|value|rs|inr)\b|total\s*bill',
  caseSensitive: false,
);
final _totalWord = RegExp(r'\btota[l1]\b', caseSensitive: false);
final _notTotal = RegExp(
  r'sub\s*-?\s*tota[l1]|total\s*(qty|quantity|items?|no\.?\b|discount|disc|tax|gst|cgst|sgst|savings?|saved|mrp|weight|wt)|'
  r'taxable|you\s*sav|saving',
  caseSensitive: false,
);
final _subtotal = RegExp(
  r'sub\s*-?\s*tota[l1]|gross\s*(amount|amt|total|value)',
  caseSensitive: false,
);
final _tax = RegExp(
  r'\b(c\s?gst|s\s?gst|i\s?gst|ut\s?gst|gst|vat|cess|service\s*charge|service\s*tax|s\.?\s?c\.?)\b',
  caseSensitive: false,
);
final _notTax = RegExp(
  r'gstin|gst\s*(no|num|reg|in\b)|vat\s*(no|reg|tin)|tin\s*no|incl|inclusive|'
  r'taxable|summary|breakup|break\s*up|details',
  caseSensitive: false,
);
final _discount = RegExp(r'\bdisc(ount|\.|\b)|\bless\b', caseSensitive: false);
final _notDiscount = RegExp(r'sav(ed|ings?|e)\b|\bmrp\b', caseSensitive: false);
final _roundOff = RegExp(
  r'round(ed|ing)?\s*-?\s*(off|of)\b|\bround(ing)?\b|\br\.?\s?off\b',
  caseSensitive: false,
);
final _headerWord = RegExp(
  r'\b(item|items|description|desc|particulars|product|qty|quantity|rate|price|'
  r'amount|amt|mrp|hsn|sac|uom|s\.?\s?no|sl|sr)\b',
  caseSensitive: false,
);
final _merchantNoise = RegExp(
  r'gstin|gst\b|fssai|\bcin\b|\bpan\b|ph\s*[:.\-]|phone|\bmob|\btel\b|e-?mail|@|www|http|\.com|'
  r'invoice|bill\s*(no|#)|receipt|cash\s*memo|\bdate\b|\btime\b|cashier|counter|'
  r'table|order|token|welcome|thank|\bkot\b|\bpos\b|'
  r'road|\brd\b|nagar|street|\bst\.|marg|lane|chowk|\bpin\b|near|opp|floor|shop\s*no|'
  r'plot|sector|building|complex|\b\d{6}\b',
  caseSensitive: false,
);
final _letters = RegExp(r'[A-Za-z]');
final _leadingSerial = RegExp(r'^\s*\d{1,3}\s*[.)\-:]?\s+(?=\S)');

// ------------------------------------------------------------------ parser

enum _Kind { total, subtotal, tax, discount, roundOff, header, other }

class _Row {
  _Row(this.row) : text = row.text, masked = maskDatesAndTimes(row.text);

  final BillRow row;
  final String text;

  /// [text] with dates and times blanked out.
  final String masked;
  _Kind kind = _Kind.other;

  /// Total keyword priority: 1 grand total … 4 plain "total".
  int totalLevel = 0;

  int get letterCount => _letters.allMatches(text).length;
  double? get confidence => row.minConfidence;
  bool get lowConf => (confidence ?? 1) < lowConfidence;

  List<NumberToken> get numbers => findNumbers(masked);

  /// The row's amount: its rightmost two-decimal number, else its rightmost
  /// number.
  NumberToken? get amount => rightmostAmount(masked);

  bool get hasMoney => numbers.any((n) => n.isMoney);
}

/// Parses recognised lines into a [ParsedBill].
ParsedBill parseBill(List<BillLine> lines) {
  final rows = [for (final r in groupRows(lines)) _Row(r)];
  for (final r in rows) {
    _classify(r);
  }

  // The item area: after the column header (or from the top when there is
  // none) up to the first summary row (total, subtotal, tax, discount,
  // round-off).
  final header = rows.indexWhere((r) => r.kind == _Kind.header);
  final start = header >= 0 ? header + 1 : 0;
  var end = rows.length;
  for (var i = start; i < rows.length; i++) {
    if (rows[i].kind != _Kind.other && rows[i].kind != _Kind.header) {
      end = i;
      break;
    }
  }

  final merchant = _merchant(rows, header >= 0 ? header : end);
  final date = _date(rows);
  final items = _items(rows, start, end, hasHeader: header >= 0);
  final summary = rows.sublist(end);
  final taxes = _taxes(summary);
  var discount = _single(summary, _Kind.discount, 'discount', positive: true);
  var roundOff = _single(summary, _Kind.roundOff, 'round-off');
  final subtotal = _single(summary, _Kind.subtotal, 'subtotal', positive: true);
  var total = _findTotal(rows);

  // ----- sum check
  final itemsSum = items.isEmpty
      ? null
      : items.fold<int>(0, (s, i) => s + i.amountPaise);
  final taxSum = taxes.fold<int>(0, (s, t) => s + t.amountPaise);
  final disc = discount.value ?? 0;
  final ro = roundOff.value ?? 0;
  SumCheck check;
  final itemReasons = <String>[];
  if (itemsSum == null || total.value == null) {
    check = SumCheck(
      itemsPaise: itemsSum,
      taxPaise: taxSum,
      discountPaise: disc,
      roundOffPaise: ro,
      totalPaise: total.value,
      note: itemsSum == null ? 'no items found' : 'no total found',
    );
  } else {
    final t = total.value!;
    // Try tax added and tax included; an unsigned round-off may be either sign.
    final roOptions = roundOff.found && !_roundOffSigned(summary)
        ? [ro, -ro]
        : [ro];
    ({TaxMode mode, int diff, int ro})? best;
    for (final mode in TaxMode.values) {
      for (final r in roOptions) {
        final computed =
            itemsSum + (mode == TaxMode.added ? taxSum : 0) - disc + r;
        final diff = t - computed;
        if (best == null || diff.abs() < best.diff.abs()) {
          best = (mode: mode, diff: diff, ro: r);
        }
      }
    }
    if (roundOff.found && best!.ro != ro) {
      roundOff = Field(best.ro, roundOff.reasons);
    }
    check = SumCheck(
      itemsPaise: itemsSum,
      taxPaise: taxSum,
      discountPaise: disc,
      roundOffPaise: roundOff.value ?? 0,
      totalPaise: t,
      mode: best!.mode,
      differencePaise: best.diff,
      note: best.mode == TaxMode.included && taxSum > 0
          ? 'tax counted as included in item prices'
          : null,
    );
    if (!check.passed) {
      final reason = 'sum check off by ${formatPaise(best.diff)}';
      total = total.unsure(reason);
      itemReasons.add(reason);
    }
  }
  if (subtotal.value != null && itemsSum != null) {
    final d = subtotal.value! - itemsSum;
    if (d.abs() > sumTolerancePaise) {
      itemReasons.add(
        'items add up to ${formatPaise(itemsSum)}, '
        'subtotal says ${formatPaise(subtotal.value!)}',
      );
    }
  }

  return ParsedBill(
    merchant: merchant,
    date: date,
    items: items,
    itemReasons: itemReasons,
    taxes: taxes,
    discount: discount,
    roundOff: roundOff,
    subtotal: subtotal,
    total: total,
    sumCheck: check,
  );
}

void _classify(_Row r) {
  final t = r.text;
  if (_grandTotal.hasMatch(t)) {
    r
      ..kind = _Kind.total
      ..totalLevel = 1;
  } else if (_netAmount.hasMatch(t)) {
    r
      ..kind = _Kind.total
      ..totalLevel = 2;
  } else if (_payable.hasMatch(t) && !_notTotal.hasMatch(t)) {
    r
      ..kind = _Kind.total
      ..totalLevel = 3;
  } else if (_subtotal.hasMatch(t)) {
    r.kind = _Kind.subtotal;
  } else if (_roundOff.hasMatch(t)) {
    r.kind = _Kind.roundOff;
  } else if (_discount.hasMatch(t) && !_notDiscount.hasMatch(t)) {
    r.kind = _Kind.discount;
  } else if (_tax.hasMatch(t) && !_notTax.hasMatch(t) && r.hasMoney) {
    r.kind = _Kind.tax;
  } else if (_totalWord.hasMatch(t) && !_notTotal.hasMatch(t)) {
    r
      ..kind = _Kind.total
      ..totalLevel = 4;
  } else if (_headerWord.allMatches(t).length >= 2 && !r.hasMoney) {
    r.kind = _Kind.header;
  }
}

// --------------------------------------------------------------- merchant

Field<String> _merchant(List<_Row> rows, int limit) {
  final top = rows.take(limit.clamp(0, _merchantRows)).toList();
  final candidates = <_Row>[];
  for (final r in top) {
    final t = r.text.trim();
    if (r.letterCount < 3) continue;
    if (r.letterCount < t.replaceAll(' ', '').length * 0.5) continue;
    if (_merchantNoise.hasMatch(t)) continue;
    if (findDates(t).isNotEmpty) continue;
    candidates.add(r);
  }
  if (candidates.isEmpty) return Field.missing('no name found in the top rows');

  // Prefer a line printed clearly larger than the rest (shop names often are).
  final heights = [
    for (final r in top)
      for (final l in r.row.lines) l.height,
  ]..sort();
  final median = heights[heights.length ~/ 2];
  double tallest(_Row r) =>
      r.row.lines.map((l) => l.height).reduce((a, b) => a > b ? a : b);
  final large = candidates.where((r) => tallest(r) >= median * 1.3).toList();
  final pick = large.isNotEmpty ? large.first : candidates.first;

  var field = Field(_clean(pick.text));
  if (pick.lowConf) field = field.unsure('low OCR confidence');
  if (large.isEmpty && rows.indexOf(pick) > 1) {
    field = field.unsure('not on the first lines');
  }
  return field;
}

String _clean(String s) => s
    .replaceAll(RegExp(r'\s{2,}'), ' ')
    .replaceAll(RegExp(r'^[^A-Za-z0-9]+|[^A-Za-z0-9.)&]+$'), '')
    .trim();

// ------------------------------------------------------------------- date

Field<BillDate> _date(List<_Row> rows) {
  final labelled = <(BillDate, _Row)>[];
  final all = <(BillDate, _Row)>[];
  for (final r in rows) {
    for (final d in findDates(r.text)) {
      all.add((d, r));
      if (RegExp(
        r'\b(date|dt|dated)\b',
        caseSensitive: false,
      ).hasMatch(r.text)) {
        labelled.add((d, r));
      }
    }
  }
  if (all.isEmpty) return Field.missing('no date found');
  final pool = labelled.isNotEmpty ? labelled : all;
  final (date, row) = pool.first;
  var field = Field(date);
  final distinct = {for (final p in pool) p.$1};
  if (distinct.length > 1) {
    field = field.unsure('several dates: ${distinct.join(', ')}');
  }
  if (row.lowConf) field = field.unsure('low OCR confidence');
  return field;
}

// ------------------------------------------------------------------ items

List<BillItem> _items(
  List<_Row> rows,
  int start,
  int end, {
  required bool hasHeader,
}) {
  // Item rows carry a two-decimal amount (or, under a column header, any
  // number at the right). Rows with letters and no amount are wrapped names.
  final entries = <({_Row row, BillItem? item})>[];
  for (var i = start; i < end; i++) {
    final r = rows[i];
    final item = _item(r, hasHeader: hasHeader);
    if (item != null) {
      entries.add((row: r, item: item));
    } else if (r.letterCount >= 2 && !_merchantNoise.hasMatch(r.text)) {
      entries.add((row: r, item: null));
    }
  }

  // Join each wrapped-name row to the item right after it when there is one
  // (name on the first line, numbers on the last), else to the item before.
  final items = <BillItem>[];
  String? pending;
  for (var i = 0; i < entries.length; i++) {
    final e = entries[i];
    if (e.item != null) {
      final item = e.item!;
      if (pending != null) {
        item.name = '$pending ${item.name}'.trim();
        item.notes.add('name joined from two lines');
        pending = null;
      }
      items.add(item);
      continue;
    }
    final text = _clean(e.row.text);
    final nextIsItem = i + 1 < entries.length && entries[i + 1].item != null;
    if (nextIsItem) {
      pending = pending == null ? text : '$pending $text';
    } else if (items.isNotEmpty) {
      items.last.name = '${items.last.name} $text'.trim();
      items.last.notes.add('name joined from two lines');
    }
  }
  return items;
}

BillItem? _item(_Row r, {required bool hasHeader}) {
  final nums = r.numbers;
  if (nums.isEmpty) return null;
  final money = nums.where((n) => n.isMoney).toList();
  if (money.isEmpty && !hasHeader) return null;
  final amount = money.isNotEmpty ? money.last : nums.last;
  if (amount.paise <= 0) return null;

  // The numeric tail: the run of numbers at the end of the row. The name is
  // everything before it.
  var tailStart = amount.start;
  for (var k = nums.indexOf(amount) - 1; k >= 0; k--) {
    final between = r.masked.substring(nums[k].end, tailStart);
    if (between.trim().replaceAll(RegExp(r'[x×*@/|:]'), '').isNotEmpty) break;
    tailStart = nums[k].start;
  }
  var name = _clean(
    r.masked.substring(0, tailStart).replaceFirst(_leadingSerial, ''),
  );
  final tail = nums.where((n) => n.start >= tailStart && n != amount).toList()
    // HSN/SAC codes (4–8 digits, no decimals) are not quantities or rates.
    ..removeWhere(
      (n) => n.decimals == 0 && n.text.replaceAll(',', '').length >= 4,
    );

  int? qty;
  int? rate;
  final reasons = <String>[];
  final notes = <String>[];
  // Find quantity × rate = amount among the other numbers (±₹1).
  for (var a = 0; a < tail.length && qty == null; a++) {
    for (var b = 0; b < tail.length; b++) {
      if (a == b) continue;
      final q = tail[a];
      final p = tail[b];
      if (q.milli <= 0 || p.paise <= 0) continue;
      final product = q.milli * p.paise ~/ 1000;
      if ((product - amount.paise).abs() <= 100) {
        qty = q.milli;
        rate = p.paise;
        break;
      }
    }
  }
  if (qty == null && tail.length == 1) {
    final only = tail.single;
    if (only.paise == amount.paise) {
      qty = 1000;
      rate = only.paise;
    } else if (only.isMoney &&
        only.paise > 0 &&
        amount.paise % only.paise == 0 &&
        amount.paise ~/ only.paise <= 99) {
      // Only a rate is printed (the quantity was missed): amount ÷ rate.
      rate = only.paise;
      qty = amount.paise ~/ only.paise * 1000;
      notes.add('quantity worked out as amount ÷ rate');
    } else if (only.isSmallInteger && only.milli > 0) {
      qty = only.milli;
    }
  } else if (qty == null && tail.length >= 2) {
    reasons.add('quantity × rate doesn\'t match the amount');
  }

  if (name.isEmpty) {
    if (r.letterCount == 0) return null; // a stray number, not an item
    reasons.add('no item name');
  }
  if (r.lowConf) reasons.add('low OCR confidence');
  return BillItem(
    name: name,
    amountPaise: amount.paise,
    quantityMilli: qty,
    ratePaise: rate,
    reasons: reasons,
    notes: notes,
  );
}

// ---------------------------------------------------------- taxes, totals

List<TaxLine> _taxes(List<_Row> summary) {
  final taxes = <TaxLine>[];
  for (final r in summary.where((r) => r.kind == _Kind.tax)) {
    final amount = r.amount;
    if (amount == null || amount.paise <= 0) continue;
    final label = _taxLabel(_tax.firstMatch(r.text)!.group(1)!);
    // The same line printed twice (summary and breakup table) counts once.
    if (taxes.any((t) => t.label == label && t.amountPaise == amount.paise)) {
      continue;
    }
    final reasons = <String>[
      if (r.lowConf) 'low OCR confidence',
      if (r.numbers.where((n) => n.isMoney).length > 2)
        'row has several amounts',
    ];
    taxes.add(
      TaxLine(
        label: label,
        amountPaise: amount.paise,
        rateBasisPoints: findPercent(r.text),
        reasons: reasons,
      ),
    );
  }
  return taxes;
}

String _taxLabel(String raw) {
  final k = raw.toLowerCase().replaceAll(RegExp(r'[\s.]'), '');
  return switch (k) {
    'cgst' => 'CGST',
    'sgst' => 'SGST',
    'igst' => 'IGST',
    'utgst' => 'UTGST',
    'gst' => 'GST',
    'vat' => 'VAT',
    'cess' => 'Cess',
    'servicetax' => 'Service tax',
    _ => 'Service charge',
  };
}

Field<int> _single(
  List<_Row> summary,
  _Kind kind,
  String what, {
  bool positive = false,
}) {
  final hits = <(int, _Row)>[];
  for (final r in summary.where((r) => r.kind == kind)) {
    final a = r.amount;
    if (a != null) hits.add((positive ? a.paise.abs() : a.paise, r));
  }
  if (hits.isEmpty) return Field.missing('no $what line');
  var field = Field(hits.first.$1);
  final distinct = {for (final h in hits) h.$1};
  if (distinct.length > 1) {
    field = field.unsure(
      'several $what lines: ${distinct.map(formatPaise).join(', ')}',
    );
  }
  if (hits.first.$2.lowConf) field = field.unsure('low OCR confidence');
  return field;
}

bool _roundOffSigned(List<_Row> summary) => summary
    .where((r) => r.kind == _Kind.roundOff)
    .any((r) => (r.amount?.negative ?? false) || r.text.contains('+'));

Field<int> _findTotal(List<_Row> rows) {
  final candidates = <(int level, int paise, _Row row)>[];
  for (var i = 0; i < rows.length; i++) {
    final r = rows[i];
    if (r.kind != _Kind.total) continue;
    var amount = r.amount;
    // "Grand Total" with its amount printed on the next row.
    if (amount == null && i + 1 < rows.length) {
      final next = rows[i + 1];
      if (next.letterCount <= 3) amount = next.amount;
    }
    if (amount == null || amount.paise <= 0) continue;
    candidates.add((r.totalLevel, amount.paise, r));
  }
  if (candidates.isEmpty) return Field.missing('no total line');
  final level = candidates.map((c) => c.$1).reduce((a, b) => a < b ? a : b);
  final best = candidates.where((c) => c.$1 == level).toList();
  // Prefer the largest amount among the strongest keyword.
  best.sort((a, b) => b.$2.compareTo(a.$2));
  var field = Field(best.first.$2);
  final distinct = {for (final c in best) c.$2};
  if (distinct.length > 1) {
    field = field.unsure(
      'several totals: ${distinct.map(formatPaise).join(', ')}',
    );
  }
  if (best.first.$3.lowConf) field = field.unsure('low OCR confidence');
  return field;
}
