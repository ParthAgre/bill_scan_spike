import 'package:bill_scan_spike/coined_preview/bill_draft.dart';
import 'package:bill_scan_spike/coined_preview/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

Txn txn(String id, int paise, DateTime at) => Txn(
  id: id,
  merchant: id,
  amountPaise: paise,
  at: at,
  source: 'UPI',
  category: 'Food',
);

void main() {
  group('rupees', () {
    test('parseRupees', () {
      expect(parseRupees('1292'), 129200);
      expect(parseRupees('1,292.5'), 129250);
      expect(parseRupees('₹ 30.75'), 3075);
      expect(parseRupees('Rs.140'), 14000);
      expect(parseRupees('-0.80'), -80);
      expect(parseRupees(''), isNull);
      expect(parseRupees('12a'), isNull);
      expect(parseRupees('1.234'), isNull);
    });

    test('formatRupees: Indian grouping, sign', () {
      expect(formatRupees(120603300), '₹12,06,033');
      expect(formatRupees(129250), '₹1,292.50');
      expect(formatRupees(14000, decimals: true), '₹140.00');
      expect(formatRupees(-400000), '−₹4,000');
      expect(formatRupees(99), '₹0.99');
    });
  });

  group('BillDraft.check follows the edits', () {
    BillDraft draft() => BillDraft(
      merchant: "Ichiraku's Ramen",
      date: DateTime(2026, 12, 4),
      totalPaise: 129200,
      items: [
        DraftItem(name: 'Katsu Curry', amountPaise: 39000),
        DraftItem(name: 'Fire Bowl', amountPaise: 35000),
        DraftItem(name: 'Peach Ice Tea', amountPaise: 13000),
        DraftItem(name: 'Wings', amountPaise: 35000),
        DraftItem(name: 'Packing', amountPaise: 1000),
      ],
      taxes: [
        DraftTax(label: 'CGST', amountPaise: 3075),
        DraftTax(label: 'SGST', amountPaise: 3075),
      ],
      roundOffPaise: 7050, // the ₹ read as 7
    );

    test('a wrong round-off fails, fixing it passes', () {
      final d = draft();
      expect(d.check.passed, isFalse);
      expect(d.check.differencePaise, -850); // closest: tax in prices
      d.roundOffPaise = 50;
      expect(d.check.passed, isTrue);
      expect(d.check.taxIncluded, isFalse);
    });

    test('a missed item fails until the user adds it', () {
      final d = draft()..roundOffPaise = 50;
      d.items.removeLast();
      expect(d.check.differencePaise, 1000);
      d.items.add(DraftItem(name: 'Packing', amountPaise: 1000));
      expect(d.check.passed, isTrue);
    });

    test('tax already in the prices', () {
      final d = BillDraft(
        totalPaise: 81138,
        items: [DraftItem(name: 'Groceries', amountPaise: 81138)],
        taxes: [
          DraftTax(label: 'CGST', amountPaise: 747),
          DraftTax(label: 'SGST', amountPaise: 747),
        ],
      );
      expect(d.check.passed, isTrue);
      expect(d.check.taxIncluded, isTrue);
    });

    test('no items: the check does not run; missing fields are listed', () {
      final d = BillDraft(totalPaise: 5000);
      expect(d.check.ran, isFalse);
      expect(d.missing, ['merchant', 'date']);
    });
  });

  group('rankMatches', () {
    final bill = DateTime(2026, 12, 4, 21, 31);
    final txns = [
      txn('same amount, next day', 129200, DateTime(2026, 12, 5, 9)),
      txn('same amount, same day', 129150, DateTime(2026, 12, 4, 21, 40)),
      txn('same amount, too far', 129200, DateTime(2026, 11, 20)),
      txn('other amount', 45800, DateTime(2026, 12, 3)),
      txn('old', 1000, DateTime(2026, 9, 1)),
    ];

    test('likely: same amount within ₹1 and 3 days, closest first', () {
      final m = rankMatches(txns, amountPaise: 129200, date: bill);
      expect(m.where((x) => x.likely).map((x) => x.txn.id), [
        'same amount, same day',
        'same amount, next day',
      ]);
      expect(m.first.reason, 'Same amount, same day');
      expect(m[1].reason, 'Same amount, a day after the bill');
    });

    test('others: within 30 days, newest first; older ones left out', () {
      final m = rankMatches(txns, amountPaise: 129200, date: bill);
      expect(m.where((x) => !x.likely).map((x) => x.txn.id), [
        'other amount',
        'same amount, too far',
      ]);
    });

    test('no amount read: nothing is likely', () {
      final m = rankMatches(txns, amountPaise: null, date: bill);
      expect(m.where((x) => x.likely), isEmpty);
    });
  });

  test('a transaction with a bill survives the JSON round trip', () {
    final t = txn('t1', 33000, DateTime(2026, 12, 4, 14, 5))
      ..bills.add(
        BillAttachment(
          imagePath: '/x/t1_1.jpg',
          addedAt: DateTime(2026, 12, 5),
          items: [(name: 'Brownie Loaded', amountPaise: 14000)],
          taxes: [(label: 'CGST', amountPaise: 100)],
          totalPaise: 33000,
          roundOffPaise: -20,
          editedAt: DateTime(2026, 12, 6),
        ),
      );
    final back = Txn.fromJson(t.toJson());
    expect(back.bills.single.roundOffPaise, -20);
    expect(back.bills.single.discountPaise, 0);
    expect(back.bills.single.editedAt, DateTime(2026, 12, 6));
    expect(back.bills.single.imagePath, '/x/t1_1.jpg');
    expect(back.bills.single.items.single.name, 'Brownie Loaded');
    expect(back.bills.single.taxes.single.amountPaise, 100);
    expect(back.bills.single.totalPaise, 33000);
  });

  test('a bill saved before round-off was kept still reads', () {
    final b = BillAttachment.fromJson({
      'image': '/x/a.jpg',
      'addedAt': '2026-12-05T17:37:38.511123',
      'items': [],
      'taxes': [],
      'totalPaise': 129200,
    });
    expect(b.roundOffPaise, 0);
    expect(b.editedAt, isNull);
  });

  test('editing a saved bill: the draft adds up as it was saved', () {
    final t = txn('t1', 129200, DateTime(2026, 12, 4, 21, 31));
    final b = BillAttachment(
      imagePath: '/x/t1_1.jpg',
      addedAt: DateTime(2026, 12, 5),
      items: [(name: 'Food', amountPaise: 123000)],
      taxes: [
        (label: 'CGST', amountPaise: 3075),
        (label: 'SGST', amountPaise: 3075),
      ],
      totalPaise: 129200,
      roundOffPaise: 50,
    );
    final d = BillDraft.fromAttachment(b, t);
    expect(d.merchant, 't1');
    expect(d.date, DateTime(2026, 12, 4, 21, 31));
    expect(d.check.passed, isTrue);
    expect(d.unsure, isEmpty);
  });
}
