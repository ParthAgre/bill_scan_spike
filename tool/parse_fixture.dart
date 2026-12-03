// Prints what the parser makes of OCR fixture files (laptop-side, no device).
//   dart run tool/parse_fixture.dart bills/fixtures/*.json
import 'dart:convert';
import 'dart:io';

import 'package:bill_scan_spike/parser/bill_parser.dart';

void main(List<String> args) {
  for (final path in args.where((a) => !a.startsWith('--'))) {
    final ocr =
        jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
    final lines = BillLine.fromOcrJson(ocr);
    stdout.writeln('==== $path (${lines.length} lines)');
    if (args.contains('--rows')) {
      for (final r in groupRows(lines)) {
        stdout.writeln('  | ${r.text}');
      }
    }
    final bill = parseBill(lines);
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(bill.toJson()));
  }
}
