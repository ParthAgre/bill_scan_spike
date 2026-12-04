// Pure Dart. Adds up bill scores per test set, gives the verdict and writes
// the markdown report.

import 'score.dart';

/// Pass marks, applied to set A (the owner's own bills) only.
const fullTotalPct = 90;
const fullDatePct = 85;
const fullItemsPct = 70;

/// Fewer labelled bills than this in set A makes the verdict provisional.
const reliableBillCount = 10;

class Ratio {
  const Ratio(this.hit, this.of);
  final int hit;
  final int of;

  /// Null when there is nothing to count.
  double? get pct => of == 0 ? null : hit * 100 / of;

  @override
  String toString() =>
      of == 0 ? 'n/a' : '$hit / $of (${pct!.toStringAsFixed(0)}%)';
}

class SetSummary {
  SetSummary(this.name, this.bills);

  final String name;
  final List<BillScore> bills;

  Ratio _flag(bool? Function(BillScore) f) {
    final scored = bills.map(f).whereType<bool>();
    return Ratio(scored.where((v) => v).length, scored.length);
  }

  int _sum(int Function(BillScore) f) => bills.fold(0, (s, b) => s + f(b));

  Ratio get total => _flag((b) => b.totalCorrect);
  Ratio get date => _flag((b) => b.dateCorrect);
  Ratio get merchant => _flag((b) => b.merchantCorrect);
  Ratio get taxes =>
      Ratio(_sum((b) => b.taxesFound), _sum((b) => b.taxesExpected));
  Ratio get itemsRight =>
      Ratio(_sum((b) => b.itemsRight), _sum((b) => b.itemsExpected));
  int get itemsFound => _sum((b) => b.itemsFound);
  int get itemsExpected => _sum((b) => b.itemsExpected);
  Ratio get sumCheck =>
      Ratio(bills.where((b) => b.sumCheckPassed).length, bills.length);
  int get failures => bills.where((b) => b.failed != null).length;

  /// Average OCR time in ms over the bills that were timed.
  int? get averageMs {
    final ms = bills.map((b) => b.ms).whereType<int>().toList();
    return ms.isEmpty ? null : (ms.reduce((a, b) => a + b) / ms.length).round();
  }

  int? get slowestMs {
    final ms = bills.map((b) => b.ms).whereType<int>();
    return ms.isEmpty ? null : ms.reduce((a, b) => a > b ? a : b);
  }
}

enum Verdict { full, reduced, postpone, none }

class VerdictLine {
  const VerdictLine(this.verdict, this.text);
  final Verdict verdict;
  final String text;
}

/// The one-line result, from set A only.
VerdictLine verdictFor(SetSummary? a) {
  if (a == null || a.bills.isEmpty) {
    return const VerdictLine(
      Verdict.none,
      'No result: set A (your own labelled bills) is empty.',
    );
  }
  final total = a.total.pct;
  final date = a.date.pct;
  final items = a.itemsRight.pct;
  String p(double? v) => v == null ? 'n/a' : '${v.toStringAsFixed(0)}%';
  final figures =
      'set A, ${a.bills.length} bills: total ${p(total)}, date ${p(date)}, '
      'items ${p(items)}';
  final provisional = a.bills.length < reliableBillCount
      ? ' Provisional: fewer than $reliableBillCount bills.'
      : '';

  final Verdict v;
  final String why;
  if (total == null || total < fullTotalPct) {
    v = Verdict.postpone;
    why = 'Postpone to build 2009 (total below $fullTotalPct%)';
  } else if (items == null || items < fullItemsPct) {
    v = Verdict.reduced;
    why = 'Reduced version: total only (items below $fullItemsPct%)';
  } else if (date == null || date < fullDatePct) {
    // Not one of the brief's cases: total and items pass, the date doesn't.
    v = Verdict.reduced;
    why =
        'Reduced version (date below $fullDatePct%; total and items '
        'pass)';
  } else {
    v = Verdict.full;
    why = 'Full version';
  }
  return VerdictLine(v, '$why — $figures.$provisional');
}

String _setTitle(String name) => switch (name) {
  'A' => 'Set A (own bills)',
  'B' => 'Set B (HF sample)',
  _ => 'Set $name',
};

/// The report as markdown. [sets] in column order; [about] lines go under
/// the title (date, phone, build).
String reportMarkdown(List<SetSummary> sets, {List<String> about = const []}) {
  SetSummary? a;
  for (final s in sets) {
    if (s.name == 'A') a = s;
  }
  final verdict = verdictFor(a);
  final out = StringBuffer()
    ..writeln('# Bill scan accuracy test')
    ..writeln()
    ..writeln('**Result: ${verdict.text}**')
    ..writeln();
  for (final line in about) {
    out.writeln('- $line');
  }
  if (about.isNotEmpty) out.writeln();

  String row(String label, String Function(SetSummary) cell) =>
      '| $label | ${sets.map(cell).join(' | ')} |';
  out
    ..writeln('| | ${sets.map((s) => _setTitle(s.name)).join(' | ')} |')
    ..writeln('|---|${sets.map((_) => '---').join('|')}|')
    ..writeln(row('Bills', (s) => '${s.bills.length}'))
    ..writeln(row('Total correct', (s) => '${s.total}'))
    ..writeln(row('Date correct', (s) => '${s.date}'))
    ..writeln(
      row(
        'Merchant correct (≥${(merchantSimilarity * 100).round()}% alike)',
        (s) => '${s.merchant}',
      ),
    )
    ..writeln(row('Tax lines found', (s) => '${s.taxes}'))
    ..writeln(
      row(
        'Items read / on the bills',
        (s) => '${s.itemsFound} / ${s.itemsExpected}',
      ),
    )
    ..writeln(row('Items with the right amount', (s) => '${s.itemsRight}'))
    ..writeln(row('Sum check passes', (s) => '${s.sumCheck}'))
    ..writeln(
      row(
        'Average OCR time',
        (s) => s.averageMs == null
            ? 'n/a'
            : '${s.averageMs} ms (slowest ${s.slowestMs})',
      ),
    )
    ..writeln(row('Images that failed to read', (s) => '${s.failures}'))
    ..writeln()
    ..writeln(
      'Pass marks, on set A only: **Full** = total ≥ $fullTotalPct%, '
      'date ≥ $fullDatePct%, items ≥ $fullItemsPct%. **Reduced** = total ≥ '
      '$fullTotalPct%, items below $fullItemsPct%. **Postpone to build '
      '2009** = total below $fullTotalPct%. Items % = expected items found '
      'with the right amount. Set B is synthetic (Hugging Face, licence '
      'unspecified) and is shown for comparison only.',
    );

  for (final s in sets) {
    out
      ..writeln()
      ..writeln('## What was missed: ${_setTitle(s.name)}')
      ..writeln();
    final missed = s.bills.where((b) => b.misses.isNotEmpty).toList();
    if (missed.isEmpty) out.writeln('Nothing: every bill fully correct.');
    for (final b in missed) {
      out.writeln(
        '- **${b.id}** (${b.image}, ${b.source}): ${b.misses.join('; ')}',
      );
    }
  }
  return out.toString();
}
