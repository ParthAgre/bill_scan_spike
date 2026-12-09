import 'dart:convert';
import 'dart:io';

import 'package:bill_scan_spike/parser/bill_parser.dart';
import 'package:flutter_test/flutter_test.dart';

/// Builds a bill from printed rows. Each row is a list of (x, text) cells;
/// rows are 40 px apart. [conf] gives every line that confidence.
List<BillLine> rowsOf(
  List<List<(double, String)>> rows, {
  double conf = 0.9,
  double angle = 0,
}) {
  final lines = <BillLine>[];
  for (var i = 0; i < rows.length; i++) {
    for (final (x, text) in rows[i]) {
      final top = 20.0 + i * 40;
      lines.add(
        BillLine(
          text: text,
          left: x,
          top: top,
          right: x + text.length * 12,
          bottom: top + 28,
          confidence: conf,
          angle: angle,
        ),
      );
    }
  }
  // ML Kit hands lines over column by column; shuffle to that order.
  lines.sort((a, b) => a.left.compareTo(b.left));
  return lines;
}

void main() {
  group('synthetic bill (real ML Kit output, emulator)', () {
    late ParsedBill bill;
    setUpAll(() {
      final ocr =
          jsonDecode(
                File(
                  'test/fixtures/synthetic_bill_ocr.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      bill = parseBill(BillLine.fromOcrJson(ocr));
    });

    test('header fields', () {
      expect(bill.merchant.value, 'SHREE GANESH SUPERMART');
      expect(bill.merchant.sure, isTrue);
      expect(bill.date.value.toString(), '2026-12-02 18:42');
    });

    test('items, including a name wrapped onto two lines', () {
      expect(bill.items.map((i) => i.amountPaise), [28500, 5600, 16500, 3000]);
      expect(bill.items[1].name, 'Tata Salt 1kg');
      expect(
        bill.items[1].quantityMilli,
        2000,
      ); // OCR missed "2": amount ÷ rate
      expect(bill.items[0].name, 'Amul Butter 500g'); // "1 285.0e" read off
      expect(bill.items[0].ratePaise, 28500);
      expect(bill.items[2].name, 'Fortune Sunflower Oil 1L');
      expect(bill.items[2].notes, contains('name joined from two lines'));
      // The "3" was read with confidence 0.44.
      expect(bill.items[3].sure, isFalse);
      expect(bill.items[3].reasons, contains('low OCR confidence'));
    });

    test('taxes, discount, round-off, total and the sum check', () {
      expect(
        [for (final t in bill.taxes) '${t.label} ${t.amountPaise}'],
        ['CGST 1340', 'SGST 1340'],
      );
      expect(bill.taxes.first.rateBasisPoints, 250);
      expect(bill.discount.value, 1000);
      expect(bill.roundOff.value, -80);
      expect(bill.subtotal.value, 53600);
      expect(bill.total.value, 55200);
      expect(bill.total.sure, isTrue);
      expect(bill.sumCheck.passed, isTrue);
      expect(bill.sumCheck.differencePaise, 0);
      expect(bill.sumCheck.mode, TaxMode.added);
    });
  });

  test('restaurant bill: service charge, GST with tax added, net amount', () {
    final bill = parseBill(
      rowsOf([
        [(20, 'Cafe Madras')],
        [(20, 'Matunga, Mumbai 400019')],
        [(20, 'Date: 15-Nov-2026'), (300, 'Time: 08:15 PM')],
        [(20, 'Item'), (250, 'Qty'), (330, 'Price'), (430, 'Amount')],
        [(20, 'Masala Dosa'), (250, '2'), (330, '120.00'), (430, '240.00')],
        [(20, 'Filter Coffee'), (250, '2'), (330, '45.00'), (430, '90.00')],
        [(20, 'Sub Total'), (430, '330.00')],
        [(20, 'Service Charge 5%'), (430, '16.50')],
        [(20, 'CGST 2.5%'), (430, '8.25')],
        [(20, 'SGST 2.5%'), (430, '8.25')],
        [(20, 'Net Amount'), (430, '363.00')],
      ]),
    );
    expect(bill.merchant.value, 'Cafe Madras');
    expect(bill.date.value.toString(), '2026-11-15 20:15');
    expect(bill.items.map((i) => (i.name, i.quantityMilli, i.ratePaise)), [
      ('Masala Dosa', 2000, 12000),
      ('Filter Coffee', 2000, 4500),
    ]);
    expect(bill.taxes.map((t) => t.label), ['Service charge', 'CGST', 'SGST']);
    expect(bill.total.value, 36300);
    expect(bill.sumCheck.passed, isTrue);
    expect(bill.sumCheck.mode, TaxMode.added);
  });

  test('retail bill with GST included in prices and an IGST breakup', () {
    final bill = parseBill(
      rowsOf([
        [(20, 'NOVA PHARMACY')],
        [(20, 'GSTIN: 29AAACN1234K1ZQ')],
        [(20, 'Bill Dt 05/10/26')],
        [(20, 'Particulars'), (300, 'Qty'), (420, 'Amt')],
        [(20, 'Crocin 650 Tab'), (300, '1'), (420, '34.00')],
        [(20, 'Volini Gel 30g'), (300, '1'), (420, '125.00')],
        [(20, 'Total'), (420, '159.00')],
        [(20, 'IGST 12% (incl.)'), (420, '17.04')],
      ]),
    );
    expect(bill.date.value.toString(), '2026-10-05');
    expect(bill.items, hasLength(2));
    expect(bill.total.value, 15900);
    // "(incl.)" is a breakup of tax already in the prices, not an extra line.
    expect(bill.taxes, isEmpty);
    expect(bill.sumCheck.passed, isTrue);
  });

  test('tax counted as included when the total equals the item sum', () {
    final bill = parseBill(
      rowsOf([
        [(20, 'Fresh Mart')],
        [(20, 'Item'), (300, 'Qty'), (420, 'Amount')],
        [(20, 'Rice 5kg'), (300, '1'), (420, '450.00')],
        [(20, 'Total'), (420, '450.00')],
        [(20, 'CGST 2.5%'), (420, '10.71')],
        [(20, 'SGST 2.5%'), (420, '10.71')],
      ]),
    );
    expect(bill.taxes, hasLength(2));
    expect(bill.sumCheck.passed, isTrue);
    expect(bill.sumCheck.mode, TaxMode.included);
  });

  test('a name wrapped after its amount line joins the item above', () {
    final bill = parseBill(
      rowsOf([
        [(20, 'Shop')],
        [(20, 'Item'), (420, 'Amount')],
        [(20, 'Dettol Liquid Handwash'), (420, '99.00')],
        [(20, 'Refill Pack 750ml')],
        [(20, 'Total'), (420, '99.00')],
      ]),
    );
    expect(bill.items.single.name, 'Dettol Liquid Handwash Refill Pack 750ml');
  });

  test('several totals: the largest wins and the total is unsure', () {
    final bill = parseBill(
      rowsOf([
        [(20, 'Shop')],
        [(20, 'Tea'), (420, '20.00')],
        [(20, 'Total'), (420, '20.00')],
        [(20, 'Total'), (420, '200.00')],
      ]),
    );
    expect(bill.total.value, 20000);
    expect(bill.total.sure, isFalse);
    expect(bill.total.reasons.join(), contains('several totals'));
  });

  test(
    'grand total beats a plain total; sub total and total qty are not totals',
    () {
      final bill = parseBill(
        rowsOf([
          [(20, 'Shop')],
          [(20, 'Soap'), (420, '40.00')],
          [(20, 'Sub Total'), (420, '40.00')],
          [(20, 'Total Qty'), (420, '1')],
          [(20, 'Total'), (420, '40.00')],
          [(20, 'Grand Total'), (420, '42.00')],
          [(20, 'Round Off'), (420, '2.00')],
        ]),
      );
      expect(bill.total.value, 4200);
      expect(bill.subtotal.value, 4000);
      expect(bill.sumCheck.passed, isTrue);
    },
  );

  test('a failed sum check marks the total and the items unsure', () {
    final bill = parseBill(
      rowsOf([
        [(20, 'Shop')],
        [(20, 'Tea'), (420, '20.00')],
        [(20, 'Coffee'), (420, '30.00')],
        [(20, 'Grand Total'), (420, '75.00')],
      ]),
    );
    expect(bill.sumCheck.passed, isFalse);
    expect(bill.sumCheck.differencePaise, 2500);
    expect(bill.total.sure, isFalse);
    expect(bill.itemReasons.join(), contains('sum check off by 25.00'));
  });

  test('total amount printed on the next row', () {
    final bill = parseBill(
      rowsOf([
        [(20, 'Shop')],
        [(20, 'Tea'), (420, '20.00')],
        [(20, 'GRAND TOTAL')],
        [(300, 'Rs. 20.00')],
      ]),
    );
    expect(bill.total.value, 2000);
  });

  test('a tilted photo still pairs names with amounts', () {
    // 3° tilt: the amount column sits ~20 px lower than the names.
    final lines = <BillLine>[];
    const rows = [
      ('Tea', '20.00'),
      ('Coffee', '30.00'),
      ('Grand Total', '50.00'),
    ];
    for (var i = 0; i < rows.length; i++) {
      final y = 100.0 + i * 40;
      lines
        ..add(
          BillLine(
            text: rows[i].$1,
            left: 20,
            top: y,
            right: 140,
            bottom: y + 28,
            angle: 3,
          ),
        )
        ..add(
          BillLine(
            text: rows[i].$2,
            left: 420,
            top: y + 21,
            right: 480,
            bottom: y + 49,
            angle: 3,
          ),
        );
    }
    final bill = parseBill(lines);
    expect(bill.items.map((i) => (i.name, i.amountPaise)), [
      ('Tea', 2000),
      ('Coffee', 3000),
    ]);
    expect(bill.total.value, 5000);
    expect(bill.sumCheck.passed, isTrue);
  });

  test('a straight page with small false angles keeps its rows', () {
    // A screenshot: rows are exact, but ML Kit gives some lines 1-3° angles
    // (owner's Petpooja bill). Undoing that tilt split names from amounts.
    final lines = <BillLine>[];
    const rows = [
      ('Fire Bowl', '350.00', 1.8),
      ('Peach Ice Tea', '130.00', 0.0),
      ('Packing', '10.00', 1.3),
      ('Total Payable Amount:', '490.00', 2.2),
    ];
    for (var i = 0; i < rows.length; i++) {
      final y = 100.0 + i * 80;
      final (name, amount, angle) = rows[i];
      lines
        ..add(
          BillLine(
            text: name,
            left: 80,
            top: y,
            right: 480,
            bottom: y + 36,
            angle: angle,
          ),
        )
        ..add(
          BillLine(
            text: amount,
            left: 1270,
            top: y + 2,
            right: 1350,
            bottom: y + 36,
            angle: angle == 0 ? 1.1 : 0,
          ),
        );
    }
    final bill = parseBill(lines);
    expect(bill.items.map((i) => (i.name, i.amountPaise)), [
      ('Fire Bowl', 35000),
      ('Peach Ice Tea', 13000),
      ('Packing', 1000),
    ]);
    expect(bill.total.value, 49000);
    expect(bill.sumCheck.passed, isTrue);
  });

  test('a round-off over ₹1 that breaks the sum is the ₹ read as a digit', () {
    final bill = parseBill(
      rowsOf([
        [(20, 'Item'), (300, 'Amount')],
        [(20, 'Ramen'), (300, '1230.00')],
        [(20, 'CGST@2.5'), (300, '30.75')],
        [(20, 'SGST@2.5'), (300, '30.75')],
        [(20, 'Round off Amount:'), (300, '70.50')],
        [(20, 'Total Payable Amount:'), (300, 'Z1292.00')],
      ]),
    );
    expect(bill.roundOff.value, 50);
    expect(bill.roundOff.sure, isFalse);
    expect(bill.roundOff.reasons.single, contains('read as 70.50'));
    expect(bill.total.value, 129200);
    expect(bill.sumCheck.passed, isTrue);
  });

  group('a tax row with its base and rate: the tax is base × rate', () {
    ParsedBill petpooja(String cgst, String sgst) => parseBill(
      rowsOf([
        [(20, 'Item'), (600, 'Price')],
        [(20, 'Ramen'), (600, '1230')],
        [(20, 'Sub Total'), (600, '₹1230.00')],
        [(20, '1230.00@ CGST@2.5 (2.5O%)'), (600, cgst)],
        [(20, '1230.00@ SGST@2.5 (2.50%)'), (600, sgst)],
        [(20, 'Round off Amount:'), (600, '₹0.50')],
        [(20, 'Total Payable Amount:'), (600, '₹1292.00')],
      ]),
    );

    test('read right: sure, and the base is not taken as the tax', () {
      final bill = petpooja('₹30.75', '₹30.75');
      expect(bill.taxes.map((t) => t.amountPaise), [3075, 3075]);
      expect(bill.taxes.map((t) => t.rateBasisPoints), [250, 250]);
      expect(bill.taxes.every((t) => t.reasons.isEmpty), isTrue);
      expect(bill.sumCheck.passed, isTrue);
    });

    test('the amount lost (₹ glued on as a letter): worked out, unsure', () {
      final bill = petpooja('R30.75', 'R30.75');
      expect(bill.taxes.map((t) => t.amountPaise), [3075, 3075]);
      expect(bill.taxes.first.reasons.first, contains('amount not read'));
      expect(bill.sumCheck.passed, isTrue);
    });

    test('the ₹ read as a digit: put right, unsure', () {
      final bill = petpooja('730.75', '230.75');
      expect(bill.taxes.map((t) => t.amountPaise), [3075, 3075]);
      expect(bill.taxes.first.reasons.first, contains('read as 730.75'));
      expect(bill.sumCheck.passed, isTrue);
    });

    test('a different amount is kept, with the expected one as the reason', () {
      final bill = petpooja('₹31.75', '₹30.75');
      expect(bill.taxes.first.amountPaise, 3175);
      expect(bill.taxes.first.reasons.first, contains('would be 30.75'));
    });
  });

  test('low OCR confidence makes the total unsure', () {
    final bill = parseBill(
      rowsOf([
        [(20, 'Shop')],
        [(20, 'Tea'), (420, '20.00')],
        [(20, 'Total'), (420, '20.00')],
      ], conf: 0.3),
    );
    expect(bill.total.reasons, contains('low OCR confidence'));
  });

  group('wrapped item names: which item gets the second line', () {
    test('numbered items, amounts on the first line: it ends the item above '
        '(the owner\'s Frullato bill)', () {
      final bill = parseBill(
        rowsOf([
          [(20, 'Frullato JM road')],
          [(20, 'No.Item'), (250, 'Qty.'), (320, 'Price Amount')],
          [(20, '1 Brownie'), (250, '1 140.00 140.00')],
          [(40, 'Loaded')],
          [(20, '2 Strawberry'), (250, '1 190.00 190.00')],
          [(40, 'Delight')],
          [(20, 'Grand Total 330.00')],
        ]),
      );
      expect(bill.items.map((i) => (i.name, i.amountPaise)), [
        ('Brownie Loaded', 14000),
        ('Strawberry Delight', 19000),
      ]);
    });

    test(
      'numbered items, amounts on the last line: it starts the item below',
      () {
        final bill = parseBill(
          rowsOf([
            [(20, 'Shop')],
            [(20, 'No Item'), (250, 'Qty Rate Amount')],
            [(20, '1 Paneer Tikka'), (250, '1 240.00 240.00')],
            [(20, '2 Veg Club')],
            [(40, 'Sandwich'), (250, '1 220.00 220.00')],
            [(20, 'Total 460.00')],
          ]),
        );
        expect(bill.items.map((i) => i.name), [
          'Paneer Tikka',
          'Veg Club Sandwich',
        ]);
      },
    );

    test('quantity first, no serials: still joined to the item below', () {
      final bill = parseBill(
        rowsOf([
          [(20, 'Shop')],
          [(20, 'Qty Item'), (300, 'Amount')],
          [(20, '2 Tea'), (300, '40.00')],
          [(20, 'Masala')],
          [(20, '1 Dosa'), (300, '90.00')],
          [(20, 'Total 130.00')],
        ]),
      );
      expect(bill.items.map((i) => i.name).last, 'Masala Dosa');
    });

    test('"285.0e": a 0 read as e is repaired, so it is a rate, not name', () {
      final bill = parseBill(
        rowsOf([
          [(20, 'Shop')],
          [(20, 'Item'), (300, 'Qty Rate'), (430, 'Amount')],
          [(20, 'Amul Butter 500g 1 285.0e'), (430, '285.00')],
          [(20, 'Total'), (430, '285.00')],
        ]),
      );
      final item = bill.items.single;
      expect(item.name, 'Amul Butter 500g');
      expect((item.quantityMilli, item.ratePaise), (1000, 28500));
    });
  });

  group('real-bill patterns (hand-built, after the owner\'s first bills)', () {
    test('supermarket: HSN codes, GST-slab headings, weights, discount in '
        'prices, OCR-damaged keywords', () {
      final bill = parseBill(
        rowsOf([
          [(20, 'Reilance Retaii Linitedogyo pulat')],
          [(20, '6STIN- 27AABCR1718E1ZP')],
          [(20, 'Date 02/12/2026 09.35 58')],
          [(20, 'HSN Code Iten Descr iption'), (300, 'Net Price  Oty  Jaiue')],
          [(20, '1) C6ST@0.00% S6ST & 0.00%')],
          [(20, '070920 DRUMSTICK kg'), (330, '120.00  0.135  16.20')],
          [(20, '081090 JUJUBE BER KG'), (330, '99.01 0.181  17-92')],
          [(20, '080112 COCONUT TENDER'), (330, '69.00  1  69.00')],
          [(20, '2) C6ST 2.50% S6ST 2.50%')],
          [(20, '120400 GDLIFE FLAX SDS 1006'), (330, '19.33  38.66')],
          [(20, 'Itens:4  Oty:19'), (430, '141.78')],
          [(20, 'Gross Saies Uaiue'), (430, '160.00')],
          [(20, 'Totai DiscOunt'), (430, '18.22')],
          [(20, 'Totai Anount Paid'), (430, '141.78')],
        ]),
      );
      expect(bill.merchant.value, 'Reilance Retaii Linited');
      expect(
        bill.items.map(
          (i) => (i.name, i.amountPaise, i.quantityMilli, i.ratePaise),
        ),
        [
          ('DRUMSTICK kg', 1620, 135, 12000),
          ('JUJUBE BER KG', 1792, 181, 9901), // "17-92" read with a hyphen
          ('COCONUT TENDER', 6900, 1000, 6900),
          ('GDLIFE FLAX SDS', 3866, 2000, 1933), // pack size "1006" dropped
        ],
      );
      expect(bill.taxes, isEmpty); // the slab headings are not tax lines
      expect(bill.subtotal.value, 16000);
      expect(bill.discount.value, 1822);
      expect(bill.total.value, 14178);
      expect(bill.sumCheck.passed, isTrue);
      expect(bill.sumCheck.discountInPrices, isTrue);
    });

    test('a curved bill: numbers on their own row above or below the name', () {
      final bill = parseBill(
        rowsOf([
          [(20, 'Shop')],
          [(20, 'Item'), (300, 'Rate  Qty  Amount')],
          [(330, '48.01  0.347  16.66')],
          [(20, 'CUCUMBER FRENCH')],
          [(20, 'CARROT REGULAR kg'), (330, '69.00  0.289')],
          [(430, '19.94')],
          [(20, 'Total'), (430, '36.60')],
        ]),
      );
      expect(bill.items.map((i) => (i.name, i.amountPaise)), [
        ('CUCUMBER FRENCH', 1666),
        ('CARROT REGULAR kg', 1994),
      ]);
      expect(bill.sumCheck.passed, isTrue);
    });

    test('₹ read as "E" before the total', () {
      final bill = parseBill(
        rowsOf([
          [(20, 'MASKAWALA & Co.')],
          [(20, 'Item'), (250, 'Qty. Price Amount')],
          [(20, 'Ginger Tea'), (250, '2 50.00 100.00')],
          [(20, 'Total Qty: 2'), (300, 'Sub Total 100.00')],
          [(20, 'Grand Total'), (300, 'E100.00')],
        ]),
      );
      expect(bill.total.value, 10000);
      expect(bill.subtotal.value, 10000);
      expect(bill.sumCheck.passed, isTrue);
    });
  });

  test('nothing recognisable gives missing fields, not a crash', () {
    final bill = parseBill(
      rowsOf([
        [(20, 'hello')],
      ]),
    );
    expect(bill.total.found, isFalse);
    expect(bill.date.found, isFalse);
    expect(bill.items, isEmpty);
    expect(bill.sumCheck.ran, isFalse);
    expect(parseBill([]).total.found, isFalse);
  });
}
