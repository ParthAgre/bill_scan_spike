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
//
// Keywords are matched on a "loose" spelling of the row (see [loose]) so that
// common OCR confusions still match: "Totai", "Anount", "Uaiue", "C6ST".
// Write patterns in plain lower case; [_kw] converts them the same way.

/// A loose spelling for keyword matching: lower case; inside words that
/// contain a letter, 0→o 1→l 5→s 6→g 8→b; then i/!/| → l, m → n, v → u.
/// Every mapping is one character for one, so positions match [text]. "Totai Anount" → "total anount", "C6ST" → "cgst".
String loose(String text) {
  final lower = text.toLowerCase().replaceAllMapped(RegExp(r'[a-z0-9]+'), (m) {
    final t = m.group(0)!;
    if (!RegExp('[a-z]').hasMatch(t)) return t;
    return t
        .replaceAll('0', 'o')
        .replaceAll('1', 'l')
        .replaceAll('5', 's')
        .replaceAll('6', 'g')
        .replaceAll('8', 'b');
  });
  return lower
      .replaceAll(RegExp('[i!|]'), 'l')
      .replaceAll('m', 'n')
      .replaceAll('v', 'u');
}

/// A keyword pattern in loose spelling (letters only; digits and regex
/// syntax are left alone).
RegExp _kw(String pattern) => RegExp(
  pattern
      .toLowerCase()
      .replaceAll('i', 'l')
      .replaceAll('m', 'n')
      .replaceAll('v', 'u'),
);

final _grandTotal = _kw(r'grand\s*-?\s*total');
final _netAmount = _kw(
  r'\bnet\s*(amount|amt|payable|total|bill|value|sales\s*value|sale\s*value)\b',
);
final _payable = _kw(
  r'(amount|amt)\s*payable|total\s*payable|payable\s*(amount|amt)|\bto\s*pay\b|'
  r'(amount|amt)\s*paid|total\s*paid|paid\s*(amount|amt)|'
  r'bill\s*(amount|amt|total)|invoice\s*(total|amount|value)|'
  r'total\s*(amount|amt|value|rs|inr)\b|total\s*bill',
);
final _totalWord = _kw(r'\btotal\b');
final _notTotal = _kw(
  r'sub\s*-?\s*total|total\s*(qty|quantity|items?|no\.?\b|discount|disc|tax|gst|cgst|sgst|savings?|saved|mrp|weight|wt)|'
  r'taxable|you\s*sav|saving',
);
final _subtotal = _kw(
  r'sub\s*-?\s*total|gross\s*(amount|amt|total|value|sales?\s*value)',
);
final _tax = _kw(
  r'\b(c\s?gst|s\s?gst|i\s?gst|ut\s?gst|gst|vat|cess|service\s*charge|service\s*tax|s\.?\s?c\.?)\b',
);
final _notTax = _kw(
  r'gstin|gst\s*(no|num|reg|in\b)|vat\s*(no|reg|tin)|tin\s*no|incl|inclusive|'
  r'taxable|summary|breakup|break\s*up|details',
);
final _discount = _kw(r'\bdisc(ount|\.|\b)|\bless\b');
final _notDiscount = _kw(r'sav(ed|ings?|e)\b|\bmrp\b');
final _roundOff = _kw(
  r'round(ed|ing)?\s*-?\s*(off|of)\b|\bround(ing)?\b|\br\.?\s?off\b',
);
// "Qty: 19", "Items: 18", "No. of items 4": counts, not money.
final _count = _kw(
  r'\b(qty|oty|quantity|items?|no\.?\s*of\s*items?)\s*[:.\-]?\s*\d',
);
final _headerWord = _kw(
  r'\b(item|items|description|desc|particulars|product|qty|quantity|rate|price|'
  r'amount|amt|value|mrp|hsn|sac|uom|s\.?\s?no|sl|sr)\b',
);
final _merchantNoise = _kw(
  r'gstin|gst\b|fssai|\bcin\b|\bpan\b|ph\s*[:.\-]|phone|\bmob|\btel\b|e-?mail|@|www|http|\.com|'
  r'invoice|bill\s*(no|#)|receipt|cash\s*memo|\bdate\b|\btime\b|cashier|counter|'
  r'table|order|token|welcome|thank|\bkot\b|\bpos\b|'
  r'road|\brd\b|nagar|street|\bst\.|marg|lane|chowk|\bpin\b|near|opp|floor|shop\s*no|'
  r'plot|sector|building|complex|\b\d{6}\b',
);
// Rows inside the item list that are not item names. (Not the merchant
// noise: its 6-digit PIN rule would hit HSN codes such as 070920.)
final _itemNoise = _kw(
  r'gstin|fssai|phone|\bmob|\btel\b|e-?mail|www|http|\.com|cashier|counter|'
  r'thank|welcome|\bdate\b|bill\s*(no|#)',
);
// Words that mark a business name at the top of a bill.
final _businessWord = _kw(
  r'\b(limited|ltd|pvt|llp|&\s*co|and\s*co|enterprises?|stores?|mart|bazaar|'
  r'super\s*market|supermarket|traders?|restaurant|cafe|hotel|kitchen|bakery|'
  r'sweets|pharmacy|medicals?|chemists?|hospital|foods?|retail)\.?',
);
final _letters = RegExp(r'[A-Za-z]');
final _leadingSerial = RegExp(r'^\s*\d{1,3}\s*[.)\-:]?\s+(?=\S)');
// An HSN/SAC code at the start of an item name ("070920 CARROT").
final _leadingHsn = RegExp(r'^\s*\d{4,8}\s+(?=\S)');

// ------------------------------------------------------------------ parser

enum _Kind { total, subtotal, tax, discount, roundOff, count, header, other }

class _Row {
  _Row(this.row)
    : text = row.text,
      lo = loose(row.text),
      masked = normalizeAmounts(maskDatesAndTimes(row.text));

  final BillRow row;
  final String text;

  /// [text] in loose spelling, for keywords.
  final String lo;

  /// [text] with dates and times blanked out and amounts repaired; every
  /// number position refers to this.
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
  var start = header >= 0 ? header + 1 : 0;
  // A column header wrapped onto a second line ("Qty  Value").
  while (header >= 0 &&
      start < rows.length &&
      rows[start].numbers.isEmpty &&
      _headerWord.hasMatch(rows[start].lo)) {
    start++;
  }
  // Tax lines don't end the list: GST-slab headings ("1) CGST 0.00% SGST
  // 0.00%") sit between items on many retail bills.
  const ends = {
    _Kind.total,
    _Kind.subtotal,
    _Kind.discount,
    _Kind.roundOff,
    _Kind.count,
  };
  var end = rows.length;
  for (var i = start; i < rows.length; i++) {
    if (ends.contains(rows[i].kind)) {
      end = i;
      break;
    }
  }

  final merchant = _merchant(rows, header >= 0 ? header : end);
  final date = _date(rows);
  final items = _items(rows, start, end, hasHeader: header >= 0);
  final summary = rows.sublist(end);
  final taxes = _taxes(rows.sublist(start));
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
    final signed = _roundOffSigned(summary);
    // Try tax added and tax included; an unsigned round-off may be either sign.
    List<int> signs(int r) => roundOff.found && !signed ? [r, -r] : [r];
    // The discount may already be taken off the item prices (the item
    // amounts are net; "Gross value" − discount = total).
    final discOptions = disc > 0 ? [disc, 0] : [0];
    ({TaxMode mode, int diff, int ro, int disc})? bestOf(List<int> roOptions) {
      ({TaxMode mode, int diff, int ro, int disc})? best;
      for (final mode in TaxMode.values) {
        for (final d in discOptions) {
          for (final r in roOptions) {
            final computed =
                itemsSum + (mode == TaxMode.added ? taxSum : 0) - d + r;
            final diff = t - computed;
            if (best == null || diff.abs() < best.diff.abs()) {
              best = (mode: mode, diff: diff, ro: r, disc: d);
            }
          }
        }
      }
      return best;
    }

    var best = bestOf(signs(ro));
    // A round-off of a rupee or more may be OCR taking the ₹ in front of it
    // for a digit ("₹0.50" read as "70.50"). Keep only its paise, but only
    // when that is what makes the bill add up.
    if (best!.diff.abs() > sumTolerancePaise && ro.abs() >= 100) {
      final kept = ro.sign * (ro.abs() % 100);
      final repaired = bestOf(signs(kept));
      if (repaired!.diff.abs() <= sumTolerancePaise) {
        best = repaired;
        roundOff = Field(kept, roundOff.reasons).unsure(
          'read as ${formatPaise(ro)}; ${formatPaise(kept)} makes the bill '
          'add up (the ₹ sign read as a digit?)',
        );
      }
    }
    if (roundOff.found && best.ro != roundOff.value) {
      roundOff = Field(best.ro, roundOff.reasons);
    }
    check = SumCheck(
      itemsPaise: itemsSum,
      taxPaise: taxSum,
      discountPaise: disc,
      roundOffPaise: roundOff.value ?? 0,
      totalPaise: t,
      mode: best.mode,
      differencePaise: best.diff,
      discountInPrices: disc > 0 && best.disc == 0,
      note: [
        if (best.mode == TaxMode.included && taxSum > 0)
          'tax counted as included in item prices',
        if (disc > 0 && best.disc == 0)
          'discount already taken off the item prices',
      ].join('; ').ifEmptyNull,
    );
    if (!check.passed) {
      final reason = 'sum check off by ${formatPaise(best.diff)}';
      total = total.unsure(reason);
      itemReasons.add(reason);
    }
  }
  if (subtotal.value != null && itemsSum != null) {
    final d = subtotal.value! - itemsSum;
    // A gross subtotal may be before the discount.
    if (d.abs() > sumTolerancePaise && (d - disc).abs() > sumTolerancePaise) {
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
  final t = r.lo;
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
  } else if (_count.hasMatch(t)) {
    r.kind = _Kind.count;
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
    if (_merchantNoise.hasMatch(r.lo)) continue;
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
  // A line with a business word ("Reliance Retail Limited", "… & Co.",
  // "… Cafe") beats size.
  final business = candidates.where((r) => _businessWord.hasMatch(r.lo));
  final pick = business.isNotEmpty
      ? business.first
      : large.isNotEmpty
      ? large.first
      : candidates.first;

  var name = _clean(pick.text);
  // Cut OCR noise after the business word ("… Limitedogyo pulat").
  // (loose() keeps the length, so its match positions fit [name].)
  final matches = _businessWord.allMatches(loose(name));
  if (matches.isNotEmpty) {
    final end = matches.last.end;
    if (end < name.length && RegExp('[A-Za-z]').hasMatch(name[end])) {
      name = name.substring(0, end);
    }
  }
  var field = Field(_clean(name));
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
  // Item rows carry an amount. Rows with letters and no amount are names:
  // either wrapped onto two lines, or split from their numbers when a curved
  // or tilted bill puts the numbers on a row of their own.
  final entries = <({_Row row, BillItem? item})>[];
  for (var i = start; i < end; i++) {
    final r = rows[i];
    if (r.kind == _Kind.tax) continue; // read by _taxes
    var item = _item(r, hasHeader: hasHeader);
    // The row's last number slipped onto a numbers-only row below ("CARROT
    // 69.00 0.289" + "19.94"): take both rows as one when quantity × rate
    // then matches and didn't before.
    if (i + 1 < end &&
        rows[i + 1].letterCount == 0 &&
        rows[i + 1].numbers.isNotEmpty &&
        (item == null || item.ratePaise == null)) {
      final joined = _Row(BillRow([...r.row.lines, ...rows[i + 1].row.lines]));
      final both = _item(joined, hasHeader: hasHeader);
      if (both != null &&
          both.ratePaise != null &&
          both.quantityMilli != null) {
        both.notes.add('amount on the next row');
        entries.add((row: joined, item: both));
        i++;
        continue;
      }
    }
    if (item != null) {
      entries.add((row: r, item: item));
    } else if (r.letterCount >= 2 &&
        !_itemNoise.hasMatch(r.lo) &&
        // GST-slab headings inside the list ("1) CGST 2.5% SGST 2.5%").
        !_tax.hasMatch(r.lo)) {
      entries.add((row: r, item: null));
    }
  }

  // A numbers-only row takes its name from the name-only row right after it,
  // else right before it.
  final used = <int>{};
  for (var i = 0; i < entries.length; i++) {
    final item = entries[i].item;
    if (item == null || item.name.isNotEmpty) continue;
    for (final j in [i + 1, i - 1]) {
      if (j < 0 || j >= entries.length || used.contains(j)) continue;
      if (entries[j].item != null) continue;
      item.name = _itemName(entries[j].row.text);
      item.notes.add('name and amounts on separate rows');
      used.add(j);
      break;
    }
    if (item.name.isEmpty) item.reasons.add('no item name');
  }

  // Remaining name-only rows are wrapped names: joined to the item right
  // after them (name first, numbers on the last line), else the one before.
  // Exception: between serials n and n+1 ("1 Brownie … 140.00" / "Loaded" /
  // "2 Strawberry … 190.00") the next item starts with its own serial, so
  // the line ends item n (numbers on the first line).
  final items = <BillItem>[];
  String? pending;
  int? lastSerial;
  for (var i = 0; i < entries.length; i++) {
    if (used.contains(i)) continue;
    final e = entries[i];
    if (e.item != null) {
      final item = e.item!;
      if (pending != null) {
        item.name = '$pending ${item.name}'.trim();
        item.notes.add('name joined from two lines');
        pending = null;
      }
      items.add(item);
      lastSerial = _serialOf(e.row.text);
      continue;
    }
    final text = _itemName(e.row.text);
    final nextIsItem =
        i + 1 < entries.length &&
        !used.contains(i + 1) &&
        entries[i + 1].item != null;
    final nextSerial = nextIsItem ? _serialOf(entries[i + 1].row.text) : null;
    final endsPrevious =
        pending == null &&
        items.isNotEmpty &&
        lastSerial != null &&
        nextSerial == lastSerial + 1;
    if (nextIsItem && !endsPrevious) {
      pending = pending == null ? text : '$pending $text';
    } else if (items.isNotEmpty) {
      items.last.name = '${items.last.name} $text'.trim();
      items.last.notes.add('name joined from two lines');
    }
  }
  return items;
}

/// The serial number a row starts with ("2 Strawberry" → 2), if any.
int? _serialOf(String text) {
  final m = _leadingSerial.firstMatch(text);
  return m == null ? null : int.parse(RegExp(r'\d+').firstMatch(m[0]!)![0]!);
}

/// An item name without a leading serial number or HSN code.
String _itemName(String text) =>
    _clean(text.replaceFirst(_leadingSerial, '').replaceFirst(_leadingHsn, ''));

/// The row's item amount: its rightmost two-decimal number. Under a column
/// header a whole number at the end of the row also counts ("Tea 2 40"),
/// but not an HSN code (leading zero or 6+ digits).
NumberToken? _itemAmount(_Row r, List<NumberToken> nums, bool hasHeader) {
  final money = nums.where((n) => n.isMoney).toList();
  if (money.isNotEmpty) return money.last;
  if (!hasHeader || nums.isEmpty || r.letterCount == 0) return null;
  final last = nums.last;
  final digits = last.text.replaceAll(RegExp(r'[^0-9]'), '');
  final atEnd = r.masked.substring(last.end).trim().isEmpty;
  if (last.decimals == 0 &&
      atEnd &&
      digits.length <= 5 &&
      !digits.startsWith('0')) {
    return last;
  }
  return null;
}

BillItem? _item(_Row r, {required bool hasHeader}) {
  final nums = r.numbers;
  final amount = _itemAmount(r, nums, hasHeader);
  if (amount == null || amount.paise <= 0) return null;

  // The numeric tail: the run of numbers at the end of the row. The name is
  // everything before it.
  var tailStart = amount.start;
  for (var k = nums.indexOf(amount) - 1; k >= 0; k--) {
    final between = r.masked.substring(nums[k].end, tailStart);
    if (between.trim().replaceAll(RegExp(r'[x×*@/|:]'), '').isNotEmpty) break;
    tailStart = nums[k].start;
  }
  final name = _itemName(r.masked.substring(0, tailStart));
  final tail = nums.where((n) => n.start >= tailStart && n != amount).toList()
    // HSN/SAC codes (4–8 digits, no decimals) are not quantities or rates.
    ..removeWhere(
      (n) => n.decimals == 0 && n.text.replaceAll(',', '').length >= 4,
    );

  int? qty;
  int? rate;
  final reasons = <String>[];
  final notes = <String>[];
  int product(NumberToken q, NumberToken p) =>
      (q.milli * p.paise + 500) ~/ 1000;

  // Quantity × rate = amount. First: a whole or 3-decimal quantity times a
  // 2-decimal rate, to the paisa (±2 for rounding). Then any pair within 1%.
  for (final strict in [true, false]) {
    for (final q in tail) {
      for (final p in tail) {
        if (qty != null || identical(q, p) || q.milli <= 0 || p.paise <= 0) {
          continue;
        }
        if (strict && (q.isMoney || !p.isMoney)) continue;
        final diff = (product(q, p) - amount.paise).abs();
        final limit = strict ? 2 : (amount.paise ~/ 100).clamp(2, 1 << 30);
        if (diff <= limit) {
          qty = q.milli;
          rate = p.paise;
        }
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
    final read = _taxAmount(r);
    if (read == null || read.paise <= 0) continue;
    final label = _taxLabel(_tax.firstMatch(r.lo)!.group(1)!);
    // The same line printed twice (summary and breakup table) counts once.
    if (taxes.any((t) => t.label == label && t.amountPaise == read.paise)) {
      continue;
    }
    final reasons = <String>[
      ?read.why,
      if (r.lowConf) 'low OCR confidence',
      if (read.why == null && r.numbers.where((n) => n.isMoney).length > 2)
        'row has several amounts',
    ];
    taxes.add(
      TaxLine(
        label: label,
        amountPaise: read.paise,
        rateBasisPoints: read.rate,
        reasons: reasons,
      ),
    );
  }
  return taxes;
}

// "1230.00@ CGST@2.5 (2.50%)   ₹30.75": the taxable amount, then the tax
// name and rate, then the tax. "@2.5" counts as the rate when "%" is misread.
final _atRate = RegExp(r'@\s?(\d{1,2}(?:\.\d{1,2})?)(?![\d,])');

/// A tax row's amount. When the row prints the taxable amount before the
/// tax name and a rate, the tax must be base × rate: the base itself is never
/// the tax, an amount whose ₹ was read as a digit ("730.75" for ₹30.75) is
/// put right, and a tax amount OCR lost is worked out (each marked unsure).
({int paise, int? rate, String? why})? _taxAmount(_Row r) {
  final key = _tax.firstMatch(loose(r.masked));
  final money = r.numbers.where((n) => n.isMoney).toList();
  var rate = findPercent(r.text);
  if (rate == null && key != null) {
    final at = _atRate.firstMatch(r.masked.substring(key.start));
    if (at != null) rate = findPercent('${at.group(1)}%');
  }
  if (key == null) {
    final a = r.amount;
    return a == null ? null : (paise: a.paise, rate: rate, why: null);
  }
  final before = money.where((n) => n.end <= key.start).toList();
  final after = money.where((n) => n.start >= key.end).toList();
  final base = before.isEmpty ? null : before.last.paise;
  final expected = base != null && rate != null
      ? (base * rate + 5000) ~/ 10000
      : null;
  final amount = after.isEmpty ? null : after.last.paise;

  if (expected == null) {
    // Nothing to check against: the old rule (rightmost amount).
    final a = amount ?? r.amount?.paise;
    return a == null ? null : (paise: a, rate: rate, why: null);
  }
  if (amount == null) {
    return (
      paise: expected,
      rate: rate,
      why:
          'amount not read; ${formatPaise(base!)} × ${formatPaise(rate!)}% '
          'is ${formatPaise(expected)}',
    );
  }
  if ((amount - expected).abs() <= 1) {
    return (paise: amount, rate: rate, why: null);
  }
  // A leading digit too many: the ₹ read as 7, 2, 3 …
  final digits = expected.toString().length;
  var mod = 1;
  for (var i = 0; i < digits; i++) {
    mod *= 10;
  }
  if (amount > expected && amount % mod == expected) {
    return (
      paise: expected,
      rate: rate,
      why:
          'read as ${formatPaise(amount)}; ${formatPaise(base!)} × '
          '${formatPaise(rate!)}% is ${formatPaise(expected)} (the ₹ sign read '
          'as a digit?)',
    );
  }
  return (
    paise: amount,
    rate: rate,
    why:
        '${formatPaise(base!)} × ${formatPaise(rate!)}% would be '
        '${formatPaise(expected)}',
  );
}

String _taxLabel(String raw) {
  final k = raw.toLowerCase().replaceAll(RegExp(r'[\s.]'), '');
  return switch (k) {
    // Loose spellings (see [loose]): igst → lgst, vat → uat.
    'cgst' => 'CGST',
    'sgst' => 'SGST',
    'lgst' => 'IGST',
    'utgst' => 'UTGST',
    'gst' => 'GST',
    'uat' => 'VAT',
    'cess' => 'Cess',
    'serulcetax' => 'Service tax',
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

extension on String {
  String? get ifEmptyNull => isEmpty ? null : this;
}
