// Re-scores test sets on the laptop from the OCR the phone saved, with no
// phone needed (for checking the scoring, and after a parser change).
//
//   dart run tool/run_eval.dart A=bills/setA B=data/sets/B [--out report.md]
//
// Each folder holds the labels and an ocr/ folder of OCR results: pull it
// from the phone after a "Run all" (docs/SOP.md §7). OCR times come from the
// saved results, so they are the phone's.
import 'dart:convert';
import 'dart:io';

import 'package:bill_scan_spike/eval/report.dart';
import 'package:bill_scan_spike/eval/score.dart';
import 'package:bill_scan_spike/eval/test_set.dart';
import 'package:bill_scan_spike/parser/bill_parser.dart';

void main(List<String> args) {
  final outAt = args.indexOf('--out');
  final out = outAt >= 0 ? args[outAt + 1] : null;
  final summaries = <SetSummary>[];
  for (final a in args) {
    if (!a.contains('=') || a.startsWith('--')) continue;
    final name = a.substring(0, a.indexOf('='));
    final set = readTestSet(name, Directory(a.substring(a.indexOf('=') + 1)));
    final scores = <BillScore>[];
    for (final e in set.entries) {
      final ocr = File('${set.ocrDir.path}/${e.imageBase}.json');
      if (!ocr.existsSync()) {
        stderr.writeln(
          '$name: no OCR for ${e.imageName} (run it on the phone)',
        );
        continue;
      }
      final j = jsonDecode(ocr.readAsStringSync()) as Map<String, dynamic>;
      scores.add(
        scoreBill(
          parseBill(BillLine.fromOcrJson(j)),
          e.truth,
          image: e.imageName,
          source: e.source,
          ms: j['recognitionMs'] as int?,
        ),
      );
    }
    for (final u in set.unused) {
      stderr.writeln('$name: label not used: $u');
    }
    if (set.unlabelled.isNotEmpty) {
      stderr.writeln(
        '$name: images without a label: ${set.unlabelled.join(', ')}',
      );
    }
    summaries.add(SetSummary(name, scores));
  }
  final md = reportMarkdown(
    summaries,
    about: ['Scored on the laptop from saved phone OCR (${DateTime.now()})'],
  );
  if (out != null) {
    File(out).writeAsStringSync(md);
    stdout.writeln('Wrote $out');
  } else {
    stdout.write(md);
  }
}
