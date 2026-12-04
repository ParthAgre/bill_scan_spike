import 'dart:convert';
import 'dart:io';

import 'package:bill_scan_spike/eval/ground_truth.dart';
import 'package:bill_scan_spike/eval/report.dart';
import 'package:bill_scan_spike/eval/score.dart';
import 'package:bill_scan_spike/eval/test_set.dart';
import 'package:bill_scan_spike/parser/bill_parser.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _json(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

BillScore _score({
  bool total = true,
  bool date = true,
  int itemsRight = 4,
  int itemsExpected = 4,
}) => BillScore(
  id: 'x',
  image: 'x.jpg',
  source: 'photo',
  totalCorrect: total,
  dateCorrect: date,
  merchantCorrect: true,
  itemsExpected: itemsExpected,
  itemsRight: itemsRight,
  itemsFound: itemsRight,
);

void main() {
  group('label values', () {
    test('amounts', () {
      expect(parsePaise('552.00'), 55200);
      expect(parsePaise('552'), 55200);
      expect(parsePaise('1,234.5'), 123450);
      expect(parsePaise('-0.80'), -80);
      expect(parsePaise(1433.6), 143360); // HF labels are JSON numbers
      expect(parsePaise(null), isNull);
      expect(parsePaise(''), isNull);
      expect(() => parsePaise('Rs 5'), throwsFormatException);
    });

    test('quantities and dates', () {
      expect(parseMilli('1.250'), 1250);
      expect(parseMilli(5), 5000);
      expect(formatMilli(1250), '1.25');
      expect(parseIsoDate('2026-12-02'), const BillDate(2026, 12, 2));
      expect(() => parseIsoDate('02/12/2026'), throwsFormatException);
    });

    test('template parses and round-trips', () {
      final t = GroundTruth.fromJson(
        't',
        _json('docs/ground_truth_template.json'),
      );
      expect(t.totalPaise, isNull);
      final e = GroundTruth.fromJson(
        'e',
        _json('docs/ground_truth_example.json'),
      );
      final again = GroundTruth.fromJson('e', e.toJson());
      expect(again.toJson(), e.toJson());
    });
  });

  test('the synthetic bill scores fully against its example label', () {
    final bill = parseBill(
      BillLine.fromOcrJson(_json('test/fixtures/synthetic_bill_ocr.json')),
    );
    final truth = GroundTruth.fromJson(
      'synthetic',
      _json('docs/ground_truth_example.json'),
    );
    final s = scoreBill(bill, truth, image: 'synthetic.jpg', source: 'photo');
    expect(s.totalCorrect, isTrue);
    expect(s.dateCorrect, isTrue);
    expect(s.merchantCorrect, isTrue);
    expect(s.itemsRight, 4);
    expect(s.itemsExpected, 4);
    expect(s.taxesFound, 2);
    expect(s.sumCheckPassed, isTrue);
    expect(s.misses, isEmpty);
  });

  test('wrong values are listed in words', () {
    final bill = parseBill(
      BillLine.fromOcrJson(_json('test/fixtures/synthetic_bill_ocr.json')),
    );
    final truth = GroundTruth(
      id: 'w',
      merchant: 'Another Shop',
      date: const BillDate(2026, 12, 3),
      totalPaise: 55300,
      items: const [TruthItem(name: 'Ghee', amountPaise: 99900)],
      taxes: const [TruthTax(label: 'IGST', amountPaise: 2680)],
    );
    final s = scoreBill(bill, truth, image: 'w.jpg', source: 'scan');
    expect(s.totalCorrect, isFalse);
    expect(s.dateCorrect, isFalse);
    expect(s.merchantCorrect, isFalse);
    expect(s.itemsRight, 0);
    expect(s.taxesFound, 0);
    final text = s.misses.join('\n');
    expect(text, contains('total: read ₹552.00, is ₹553.00'));
    expect(text, contains('items missed: Ghee ₹999.00'));
    expect(text, contains('not on the bill'));
    expect(text, contains('tax lines missed: IGST ₹26.80'));
  });

  test('a value the label leaves out is not scored', () {
    final s = scoreBill(
      parseBill(const []),
      const GroundTruth(id: 'n'),
      image: 'n.jpg',
      source: 'photo',
    );
    expect(s.totalCorrect, isNull);
    expect(s.dateCorrect, isNull);
    expect(SetSummary('A', [s]).total.of, 0);
  });

  group('merchant names', () {
    test('OCR slips within 80% count', () {
      expect(
        merchantMatches('Reilance Retaii Linited', 'Reliance Retail Limited'),
        isTrue,
      );
    });
    test('a shorter or longer form counts', () {
      expect(
        merchantMatches('Maskawala Cafe', 'Maskawala Cafe Pvt Ltd'),
        isTrue,
      );
    });
    test('a different or tiny name does not', () {
      expect(merchantMatches('Cafe', 'Maskawala Cafe'), isFalse);
      expect(merchantMatches('Big Bazaar', 'DMart'), isFalse);
      expect(merchantMatches(null, 'DMart'), isFalse);
    });
  });

  test('tax labels: GST/Tax matches any GST line, else exact', () {
    expect(taxLabelsMatch('CGST', 'cgst'), isTrue);
    expect(taxLabelsMatch('GST', 'IGST'), isTrue);
    expect(taxLabelsMatch('CGST', 'SGST'), isFalse);
  });

  group('verdict (set A)', () {
    List<BillScore> bills(int n, BillScore Function(int i) f) => [
      for (var i = 0; i < n; i++) f(i),
    ];

    test('full', () {
      final v = verdictFor(SetSummary('A', bills(10, (_) => _score())));
      expect(v.verdict, Verdict.full);
      expect(v.text, isNot(contains('Provisional')));
    });
    test('reduced when items are below 70%', () {
      final v = verdictFor(
        SetSummary('A', bills(10, (_) => _score(itemsRight: 2))),
      );
      expect(v.verdict, Verdict.reduced);
    });
    test('postpone when the total is below 90%', () {
      final v = verdictFor(
        SetSummary('A', bills(10, (i) => _score(total: i > 1))),
      );
      expect(v.verdict, Verdict.postpone);
      expect(v.text, contains('total 80%'));
    });
    test('exactly 90% total still passes', () {
      final v = verdictFor(
        SetSummary('A', bills(10, (i) => _score(total: i > 0))),
      );
      expect(v.verdict, Verdict.full);
    });
    test('reduced when only the date misses its mark', () {
      final v = verdictFor(
        SetSummary('A', bills(10, (i) => _score(date: i > 2))),
      );
      expect(v.verdict, Verdict.reduced);
      expect(v.text, contains('date below 85%'));
    });
    test('provisional under 10 bills; none when empty', () {
      expect(
        verdictFor(SetSummary('A', bills(3, (_) => _score()))).text,
        contains('Provisional'),
      );
      expect(verdictFor(null).verdict, Verdict.none);
    });
  });

  test('report: result line first, one column per set', () {
    final md = reportMarkdown([
      SetSummary('A', [_score()]),
      SetSummary('B', [_score(total: false)]),
    ]);
    final lines = md.split('\n');
    expect(lines[2], startsWith('**Result: Full version'));
    expect(md, contains('| | Set A (own bills) | Set B (HF sample) |'));
    expect(md, contains('| Total correct | 1 / 1 (100%) | 0 / 1 (0%) |'));
  });

  test('test-set folder: labels, photo + scan, drafts and strays', () {
    final dir = Directory.systemTemp.createTempSync('set_');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/bill01.json').writeAsStringSync('{"total": "10.00"}');
    File('${dir.path}/bill01.jpg').writeAsBytesSync([0]);
    File('${dir.path}/bill01.scan.jpg').writeAsBytesSync([0]);
    File('${dir.path}/bill02.draft.json').writeAsStringSync('{}');
    File('${dir.path}/bill02.jpg').writeAsBytesSync([0]);
    File('${dir.path}/bill03.json').writeAsStringSync('{"total": "x"}');
    final set = readTestSet('A', dir);
    expect(
      [for (final e in set.entries) '${e.imageName}:${e.source}'],
      ['bill01.jpg:photo', 'bill01.scan.jpg:scan'],
    );
    expect(set.unlabelled, ['bill02.jpg']);
    expect(set.unused.single, startsWith('bill03.json'));
  });
}
