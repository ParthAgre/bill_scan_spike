// Pure Dart. Compares the parser's output with a bill's ground truth.

import 'dart:math' as math;

import '../parser/bill_parser.dart';
import 'ground_truth.dart';

/// A merchant name counts as correct at this similarity or above (OCR often
/// gets a letter or two wrong: "Reilance Retaii" for "Reliance Retail").
const merchantSimilarity = 0.8;

/// The result of one bill.
class BillScore {
  BillScore({
    required this.id,
    required this.image,
    required this.source,
    this.ms,
    this.totalCorrect,
    this.dateCorrect,
    this.merchantCorrect,
    this.taxesExpected = 0,
    this.taxesFound = 0,
    this.itemsExpected = 0,
    this.itemsFound = 0,
    this.itemsRight = 0,
    this.sumCheckPassed = false,
    List<String>? misses,
    this.failed,
  }) : misses = misses ?? [];

  /// A bill whose image couldn't be read at all: counts as wrong everywhere.
  factory BillScore.failed(
    GroundTruth truth, {
    required String image,
    required String source,
    required String error,
  }) => BillScore(
    id: truth.id,
    image: image,
    source: source,
    totalCorrect: truth.totalPaise == null ? null : false,
    dateCorrect: truth.date == null ? null : false,
    merchantCorrect: truth.merchant == null ? null : false,
    taxesExpected: truth.taxes.length,
    itemsExpected: truth.items.length,
    failed: error,
    misses: ['could not read the image: $error'],
  );

  final String id;
  final String image;

  /// "scan" (document scanner) or "photo".
  final String source;

  /// OCR time; null when not measured (laptop runs of saved OCR).
  final int? ms;

  /// Null when the ground truth doesn't give the value (not scored).
  final bool? totalCorrect;
  final bool? dateCorrect;
  final bool? merchantCorrect;

  final int taxesExpected;

  /// Expected tax lines that were found with the right amount.
  final int taxesFound;

  final int itemsExpected;

  /// Items the parser returned (right or wrong).
  final int itemsFound;

  /// Expected items that were found with the right amount.
  final int itemsRight;
  final bool sumCheckPassed;

  /// What was wrong or missing, in words.
  final List<String> misses;
  final String? failed;
}

/// Scores [bill] against [truth].
BillScore scoreBill(
  ParsedBill bill,
  GroundTruth truth, {
  required String image,
  required String source,
  int? ms,
}) {
  final misses = <String>[];
  String rs(int? p) => p == null ? 'nothing' : '₹${formatPaise(p)}';

  bool? totalOk;
  if (truth.totalPaise != null) {
    totalOk = bill.total.value == truth.totalPaise;
    if (!totalOk) {
      misses.add(
        'total: read ${rs(bill.total.value)}, is ${rs(truth.totalPaise)}',
      );
    }
  }

  bool? dateOk;
  if (truth.date != null) {
    dateOk = bill.date.value == truth.date;
    if (!dateOk) {
      misses.add(
        'date: read ${bill.date.value?.isoDate ?? 'nothing'}, '
        'is ${truth.date!.isoDate}',
      );
    }
  }

  bool? merchantOk;
  if (truth.merchant != null) {
    merchantOk = merchantMatches(bill.merchant.value, truth.merchant!);
    if (!merchantOk) {
      misses.add(
        'merchant: read "${bill.merchant.value ?? ''}", '
        'is "${truth.merchant}"',
      );
    }
  }

  // Items: each expected item takes an unused parsed item with the same
  // amount, the one with the most similar name first.
  final unused = [...bill.items];
  var itemsRight = 0;
  final missedItems = <String>[];
  for (final t in truth.items) {
    BillItem? best;
    var bestSim = -1.0;
    for (final p in unused) {
      if (p.amountPaise != t.amountPaise) continue;
      final sim = similarity(p.name, t.name);
      if (sim > bestSim) {
        best = p;
        bestSim = sim;
      }
    }
    if (best == null) {
      missedItems.add('${t.name} ${rs(t.amountPaise)}');
    } else {
      unused.remove(best);
      itemsRight++;
    }
  }
  if (missedItems.isNotEmpty) {
    misses.add('items missed: ${missedItems.join('; ')}');
  }
  if (unused.isNotEmpty) {
    misses.add(
      'items read that are not on the bill: '
      '${[for (final p in unused) '${p.name} ${rs(p.amountPaise)}'].join('; ')}',
    );
  }

  // Tax lines: same amount and a matching label (a generic "GST"/"Tax" label
  // on either side matches any GST-type line).
  final unusedTax = [...bill.taxes];
  var taxesFound = 0;
  final missedTax = <String>[];
  for (final t in truth.taxes) {
    final i = unusedTax.indexWhere(
      (p) => p.amountPaise == t.amountPaise && taxLabelsMatch(p.label, t.label),
    );
    if (i < 0) {
      missedTax.add('${t.label} ${rs(t.amountPaise)}');
    } else {
      unusedTax.removeAt(i);
      taxesFound++;
    }
  }
  if (missedTax.isNotEmpty) {
    misses.add('tax lines missed: ${missedTax.join('; ')}');
  }

  if (!bill.sumCheck.passed) {
    misses.add(
      bill.sumCheck.ran
          ? 'sum check failed by ${rs(bill.sumCheck.differencePaise!.abs())}'
          : 'sum check not possible (${bill.sumCheck.note})',
    );
  }

  return BillScore(
    id: truth.id,
    image: image,
    source: source,
    ms: ms,
    totalCorrect: totalOk,
    dateCorrect: dateOk,
    merchantCorrect: merchantOk,
    taxesExpected: truth.taxes.length,
    taxesFound: taxesFound,
    itemsExpected: truth.items.length,
    itemsFound: bill.items.length,
    itemsRight: itemsRight,
    sumCheckPassed: bill.sumCheck.passed,
    misses: misses,
  );
}

/// Correct when the names are at least [merchantSimilarity] alike, or one
/// holds the other (a read "Maskawala Cafe" for "Maskawala Cafe Pvt Ltd"),
/// as long as the shorter has 6+ letters and half the longer's length.
bool merchantMatches(String? read, String truth) {
  if (read == null) return false;
  final a = _norm(read);
  final b = _norm(truth);
  if (a.isEmpty || b.isEmpty) return false;
  if (similarity(read, truth) >= merchantSimilarity) return true;
  final short = a.length <= b.length ? a : b;
  final long = a.length <= b.length ? b : a;
  return short.length >= 6 &&
      short.length * 2 >= long.length &&
      long.contains(short);
}

const _gstFamily = {'cgst', 'sgst', 'igst', 'utgst', 'gst', 'tax', 'vat'};

bool taxLabelsMatch(String read, String truth) {
  final a = _norm(read);
  final b = _norm(truth);
  if (a == b) return true;
  final generic = {'gst', 'tax'};
  return (generic.contains(a) && _gstFamily.contains(b)) ||
      (generic.contains(b) && _gstFamily.contains(a));
}

/// 1 − edit distance ÷ longer length, on lower-case letters and digits.
double similarity(String a, String b) {
  final x = _norm(a);
  final y = _norm(b);
  if (x.isEmpty && y.isEmpty) return 1;
  final longer = math.max(x.length, y.length);
  return 1 - _levenshtein(x, y) / longer;
}

String _norm(String s) => s.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');

int _levenshtein(String a, String b) {
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      cur[j] = math.min(
        math.min(cur[j - 1] + 1, prev[j] + 1),
        prev[j - 1] + cost,
      );
    }
    prev = cur;
  }
  return prev[b.length];
}
