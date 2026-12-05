// Pure Dart. Rebuilds printed rows from OCR lines.
//
// ML Kit returns text column by column (all item names, then the amounts),
// so an item and its amount at the far right arrive as separate lines. Lines
// whose vertical extents overlap enough are put back into one row.

import 'dart:math' as math;

import 'bill_line.dart';

/// Lines with a larger tilt than this are ignored when estimating the skew.
const _maxSkewDegrees = 15.0;

/// Two lines are in the same row when their vertical overlap is at least this
/// share of the shorter line's height.
const rowOverlapShare = 0.5;

/// One printed row: its lines from left to right.
class BillRow {
  BillRow(this.lines);

  final List<BillLine> lines;

  /// The row's text: its lines joined left to right with two spaces, so
  /// column gaps stay visible.
  String get text => lines.map((l) => l.text).join('  ');

  /// The lowest OCR confidence in the row (null if none is known).
  double? get minConfidence {
    double? min;
    for (final l in lines) {
      final c = l.confidence;
      if (c != null && (min == null || c < min)) min = c;
    }
    return min;
  }

  double get left => lines.map((l) => l.left).reduce(math.min);
  double get right => lines.map((l) => l.right).reduce(math.max);

  @override
  String toString() => 'BillRow("$text")';
}

/// The median tilt of the lines, in degrees (0 when unknown).
///
/// ML Kit reports exactly 0 for many short lines (a lone amount), which
/// would pull the median to 0 on a tilted photo, so exact zeros are ignored.
double estimateSkew(List<BillLine> lines) {
  final angles = [
    for (final l in lines)
      if (l.angle != null && l.angle != 0 && l.angle!.abs() <= _maxSkewDegrees)
        l.angle!,
  ]..sort();
  if (angles.isEmpty) return 0;
  return angles[angles.length ~/ 2];
}

/// Groups [lines] into rows, top to bottom; each row left to right.
///
/// The estimated tilt is used only when it lines up more lines than no tilt
/// does. On a straight page (a screenshot) ML Kit still reports small angles
/// on some lines (0.5–3°); undoing that false tilt pushed the amounts at the
/// far right off their names' rows.
List<BillRow> groupRows(List<BillLine> lines) {
  if (lines.isEmpty) return [];
  final skew = estimateSkew(lines);
  final straight = _groupRows(lines, 0);
  if (skew == 0) return straight;
  final tilted = _groupRows(lines, skew);
  return tilted.length <= straight.length ? tilted : straight;
}

List<BillRow> _groupRows(List<BillLine> lines, double skewDegrees) {
  // Undo the page's tilt: rotate each centre by −skew, so a slightly tilted
  // photo still lines up an item with its amount.
  final skew = skewDegrees * math.pi / 180;
  final cosA = math.cos(skew);
  final sinA = math.sin(skew);
  double y(BillLine l) => -sinA * l.centerX + cosA * l.centerY;
  double x(BillLine l) => cosA * l.centerX + sinA * l.centerY;

  final sorted = [...lines]..sort((a, b) => y(a).compareTo(y(b)));
  final rows = <({List<BillLine> lines, double top, double bottom})>[];
  for (final line in sorted) {
    final cy = y(line);
    final half = line.height / 2;
    final top = cy - half;
    final bottom = cy + half;
    // Join the row (among the last few) with the largest overlap.
    var best = -1;
    var bestShare = 0.0;
    for (var i = rows.length - 1; i >= 0 && i >= rows.length - 3; i--) {
      final r = rows[i];
      final overlap = math.min(bottom, r.bottom) - math.max(top, r.top);
      final shorter = math.min(bottom - top, r.bottom - r.top);
      if (shorter <= 0) continue;
      final share = overlap / shorter;
      if (share >= rowOverlapShare && share > bestShare) {
        best = i;
        bestShare = share;
      }
    }
    if (best < 0) {
      rows.add((lines: [line], top: top, bottom: bottom));
    } else {
      final r = rows[best];
      r.lines.add(line);
      // Keep the band of the row's first line, so a tall row doesn't swallow
      // the next one.
    }
  }
  return [
    for (final r in rows)
      BillRow(r.lines..sort((a, b) => x(a).compareTo(x(b)))),
  ];
}
