import 'package:bill_scan_spike/parser/amounts.dart';
import 'package:bill_scan_spike/parser/dates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('findNumbers', () {
    List<int> paise(String s) => [for (final n in findNumbers(s)) n.paise];

    test('Indian and Western grouping, decimals', () {
      expect(paise('Total 1,23,456.78'), [12345678]);
      expect(paise('Amount 123,456.50'), [12345650]);
      expect(paise('552.00'), [55200]);
      expect(paise('Qty 2'), [200]);
    });

    test('signs: leading minus, unicode minus, trailing minus', () {
      expect(paise('Discount -10.00'), [-1000]);
      expect(paise('Round off −0.80'), [-80]);
      expect(paise('Less 25.00-'), [-2500]);
    });

    test('skips numbers glued to letters and percentages', () {
      expect(paise('Amul Butter 500g'), isEmpty);
      expect(paise('GSTIN 27ABCDE1234F1Z5'), isEmpty);
      expect(paise('CGST @2.5% 13.40'), [1340]);
    });

    test('currency prefixes', () {
      expect(paise('Rs 552.00'), [55200]);
      expect(paise('Rs.552.00'), [55200]);
      expect(paise('₹552'), [55200]);
      expect(paise('INR 1,050.00'), [105000]);
      // ₹ misread as a letter (owner's Petpooja screenshot).
      expect(paise('Z1292.00'), [129200]);
      expect(paise('T30.75'), [3075]);
    });

    test('repairs O read as 0 inside numbers, not in words', () {
      expect(paise('1O5.0O'), [10500]);
      expect(repairDigits('TOTAL 1O0.00'), 'TOTAL 100.00');
    });

    test('three-decimal quantity keeps its exact value', () {
      final n = findNumbers('1.250').single;
      expect(n.milli, 1250);
      expect(n.decimals, 3);
      expect(n.isMoney, isFalse);
    });

    test('rightmostAmount prefers two-decimal numbers', () {
      expect(rightmostAmount('Parle-G 3 10.00 30.00')!.paise, 3000);
      expect(rightmostAmount('Item 12 30.00 2')!.paise, 3000);
      expect(rightmostAmount('no numbers'), isNull);
    });

    test('findPercent and formatPaise', () {
      expect(findPercent('CGST @2.5%'), 250);
      expect(findPercent('GST 18 %'), 1800);
      expect(formatPaise(55200), '552.00');
      expect(formatPaise(-80), '-0.80');
    });
  });

  group('findDates (day first)', () {
    String one(String s) => findDates(s).single.toString();

    test('numeric formats', () {
      expect(one('Date: 02/12/2026'), '2026-12-02');
      expect(one('02-12-26'), '2026-12-02');
      expect(one('2.12.2026'), '2026-12-02');
      expect(one('2026-12-02'), '2026-12-02');
    });

    test('month names', () {
      expect(one('02 Dec 2026'), '2026-12-02');
      expect(one('2-DEC-26'), '2026-12-02');
      expect(one('Dec 2, 2026'), '2026-12-02');
      expect(one('02 September 2026'), '2026-09-02');
    });

    test('with a time', () {
      expect(one('Date: 02/12/2026 18:42'), '2026-12-02 18:42');
      expect(one('02/12/2026 06:42 PM'), '2026-12-02 18:42');
      expect(one('02-Dec-2026 12:05 AM'), '2026-12-02 00:05');
    });

    test('rejects impossible dates', () {
      expect(findDates('31/02/2026'), isEmpty);
      expect(findDates('29/02/2026'), isEmpty);
      expect(findDates('29/02/2028'), hasLength(1));
      expect(findDates('13/13/2026'), isEmpty);
    });

    test('amounts are not dates or times', () {
      expect(findDates('CGST 13.40'), isEmpty);
      expect(maskDatesAndTimes('CGST 13.40'), 'CGST 13.40');
      expect(
        maskDatesAndTimes('Dt 02/12/2026 18:42 Amt 5.00').trim(),
        startsWith('Dt'),
      );
      expect(
        findNumbers(
          maskDatesAndTimes('Dt 02/12/2026 18:42 Amt 5.00'),
        ).map((n) => n.paise),
        [500],
      );
    });
  });
}
