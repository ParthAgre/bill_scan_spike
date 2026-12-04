// Writes a draft label (<id>.draft.json) from what the parser reads in saved
// OCR, so labelling set A starts from a filled form. Laptop only.
//
//   dart run tool/draft_labels.dart bills/fixtures/bill07.json [...] --out bills/setA
//
// A draft is the parser's guess, not the truth: check every field against the
// paper bill, fix it, then save it as <id>.json (drafts are never scored).
import 'dart:convert';
import 'dart:io';

import 'package:bill_scan_spike/eval/ground_truth.dart';
import 'package:bill_scan_spike/parser/bill_parser.dart';

void main(List<String> args) {
  final outAt = args.indexOf('--out');
  final out = Directory(outAt >= 0 ? args[outAt + 1] : 'bills/setA')
    ..createSync(recursive: true);
  for (var i = 0; i < args.length; i++) {
    if (i == outAt || i == outAt + 1) continue;
    final file = File(args[i]);
    final id = file.uri.pathSegments.last.replaceAll(RegExp(r'\.json$'), '');
    final ocr = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    final draft = GroundTruth.draftFrom(
      id,
      parseBill(BillLine.fromOcrJson(ocr)),
    );
    final target = File('${out.path}/$id.draft.json');
    if (target.existsSync() || File('${out.path}/$id.json').existsSync()) {
      stdout.writeln('skipped $id: a label or draft already exists');
      continue;
    }
    target.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(draft.toJson()),
    );
    stdout.writeln('wrote ${target.path}');
  }
}
