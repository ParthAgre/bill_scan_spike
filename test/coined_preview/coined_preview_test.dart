import 'package:bill_scan_spike/coined_preview/bill_draft.dart';
import 'package:bill_scan_spike/coined_preview/ledger.dart';
import 'package:bill_scan_spike/coined_preview/ledger_store.dart';
import 'package:bill_scan_spike/coined_preview/split_math.dart';
import 'package:bill_scan_spike/parser/bill_parser.dart';
import 'package:flutter_test/flutter_test.dart';

Txn txn(String id, int paise, DateTime at, {String? merchant}) => Txn(
  id: id,
  merchant: merchant ?? id,
  amountPaise: paise,
  at: at,
  source: 'UPI',
  category: 'Food',
);

/// The design's Chai Kona Café bill, split with Riya and Kabir.
Txn chaiKona() => LedgerStore.seed().firstWhere((t) => t.id == 'ck');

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

    test('formatRupees and plainRupees', () {
      expect(formatRupees(120603300), '₹12,06,033');
      expect(formatRupees(129250), '₹1,292.50');
      expect(formatRupees(14000, decimals: true), '₹140.00');
      expect(formatRupees(-400000), '−₹4,000');
      expect(plainRupees(129250), '1292.50');
      expect(plainRupees(-80), '-0.80');
      expect(plainRupees(14000), '140');
    });
  });

  group('a read bill', () {
    ParsedBill parsed({required int total, List<TaxLine> taxes = const []}) =>
        ParsedBill(
          merchant: const Field('Ichiraku\'s Ramen'),
          date: const Field(null, ['not found']),
          items: [
            BillItem(name: 'Katsu Curry', amountPaise: 39000),
            BillItem(
              name: 'Cold coffee',
              amountPaise: 48000,
              quantityMilli: 3000,
              reasons: ['low OCR confidence'],
            ),
          ],
          taxes: taxes,
          discount: const Field(null),
          roundOff: const Field(-20),
          subtotal: const Field(null),
          total: Field(total),
          sumCheck: const SumCheck(
            itemsPaise: 0,
            taxPaise: 0,
            discountPaise: 0,
            roundOffPaise: 0,
            totalPaise: null,
          ),
        );

    test('items keep their quantity and doubts; tax is added', () {
      final r = ReadBill.fromParsed(
        parsed(
          total: 91280,
          taxes: [
            const TaxLine(
              label: 'CGST',
              amountPaise: 2150,
              rateBasisPoints: 250,
            ),
            const TaxLine(
              label: 'SGST',
              amountPaise: 2150,
              rateBasisPoints: 250,
            ),
          ],
        ),
        imagePath: '/x/a.jpg',
      );
      expect(r.bill.items[1].qty, 3);
      expect(r.bill.items[1].unsure, 'low OCR confidence');
      expect(r.bill.charges.map((c) => c.label), [
        'CGST 2.5%',
        'SGST 2.5%',
        'Round-off',
      ]);
      expect(r.bill.taxIncluded, isFalse);
      expect(r.bill.totalPaise, 91280);
      expect(r.unsure.keys, ['date']);
      expect(r.bill.unsureCount, 1);
    });

    test('tax already in the prices is shown, not added', () {
      final r = ReadBill.fromParsed(
        parsed(
          total: 86980,
          taxes: [const TaxLine(label: 'CGST', amountPaise: 2150)],
        ),
      );
      expect(r.bill.taxIncluded, isTrue);
      expect(r.bill.totalPaise, 86980);
    });
  });

  group('which payment', () {
    final bill = DateTime(2026, 12, 7, 18, 20);

    test('two that could fit: ask, best first, nothing added alone', () {
      final m = findMatches(
        LedgerStore.seed(),
        amountPaise: 214800,
        date: bill,
        merchant: 'FRESH BASKET MART',
      );
      expect(m.map((x) => x.txn.id), ['fb', 'fb2']);
      expect(m.first.clear, isTrue);
      expect(m.first.sameShop, isTrue);
      expect(m[1].clear, isFalse);
      expect(clearMatch(m), isNull);
    });

    test('one clear match: added without asking', () {
      final m = findMatches(
        LedgerStore.seed(),
        amountPaise: 33000,
        date: DateTime(2026, 12, 4, 14, 4),
        merchant: 'Frullato , JM road',
      );
      expect(clearMatch(m)?.txn.id, 's1');
    });

    test('payments with a bill, far away or a different amount: none', () {
      final t = [
        txn('far', 33000, DateTime(2026, 11, 20)),
        txn('other', 90000, DateTime(2026, 12, 4)),
        txn('billed', 33000, DateTime(2026, 12, 4))
          ..bill = TxnBill(readAt: DateTime(2026, 12, 4)),
      ];
      expect(
        findMatches(t, amountPaise: 33000, date: DateTime(2026, 12, 4)),
        isEmpty,
      );
    });
  });

  group('split by items', () {
    test('the design\'s numbers: Riya ₹506, Kabir ₹484, you ₹396', () {
      final t = chaiKona();
      final r = splitShares(t.bill!, t.split!);
      expect(r.complete, isTrue);
      expect(r.of('riya').totalPaise, 50600);
      expect(r.of('kabir').totalPaise, 48400);
      expect(r.of(me).totalPaise, 39600);
      expect(r.of('riya').itemCount, 3);
    });

    test('the design\'s default: everything yours, Save off', () {
      final t = chaiKona();
      final allMine = TxnSplit(
        people: [me],
        assign: [
          for (final i in t.bill!.items) {me: i.qty},
        ],
      );
      final r = splitShares(t.bill!, allMine, totalPaise: 138600);
      expect(r.of(me).totalPaise, 138600);
      expect(r.complete, isTrue);
      expect(r.valid, isFalse); // nobody else on the bill
      // Riya added but given nothing: still not valid.
      final r2 = splitShares(
        t.bill!,
        TxnSplit(people: [me, 'riya'], assign: allMine.assign),
      );
      expect(r2.of('riya').totalPaise, 0);
      expect(r2.valid, isFalse);
    });

    test('shared ÷ 3 with leftover paise: payer first, then in order', () {
      final b = TxnBill(
        readAt: DateTime(2026),
        items: [TxnItem(name: 'Pizza', amountPaise: 100100)], // ₹1,001
        charges: [TxnCharge(label: 'GST', amountPaise: 5000)],
      );
      final s = TxnSplit(
        people: [me, 'riya', 'kabir'],
        assign: [
          {me: 1, 'riya': 1, 'kabir': 1},
        ],
      );
      final r = splitShares(b, s);
      // 100100 ÷ 3 = 33366 r 2: you and Riya get a paisa each.
      expect([for (final x in r.shares) x.itemsPaise], [33367, 33367, 33366]);
      // GST by largest remainder: 1667 + 1667 + 1666 = 5000.
      expect([for (final x in r.shares) x.chargesPaise], [1667, 1667, 1666]);
      expect(r.shares.fold(0, (a, x) => a + x.totalPaise), 105100);
      expect(r.valid, isTrue);
    });

    test('an item with no one blocks Save', () {
      final t = chaiKona();
      t.split!.assign[0] = {};
      final r = splitShares(t.bill!, t.split!);
      expect(r.valid, isFalse);
      expect(r.unassignedPaise, 24000);
      // The sandwich's part of the charges is kept back, not loaded onto
      // the others: Riya has 220 of 1260 items, so 10% charges = ₹22.
      expect(r.of('riya').totalPaise, 22000 + 2200);
      expect(r.of(me).totalPaise, 39600); // no leftover to you yet
    });

    test('a quantity item with 2 of 3 units given out blocks Save', () {
      final t = chaiKona();
      t.split!.assign[1] = {'riya': 1, 'kabir': 1};
      final r = splitShares(t.bill!, t.split!);
      expect(r.valid, isFalse);
      expect(r.unassignedCount, 1);
      expect(r.unassignedPaise, 16000);
      expect(r.of('riya').itemsPaise, 24000 + 16000 + 6000);
    });

    test('a negative discount is shared too, and the sum still holds', () {
      final t = chaiKona();
      t.bill!.charges.add(TxnCharge(label: 'Discount', amountPaise: -10000));
      final r = splitShares(t.bill!, t.split!, totalPaise: 128600);
      // Riya had 460 of 1260: −₹36.50 of the discount (largest remainder).
      expect(r.of('riya').totalPaise, 50600 - 3651);
      expect(r.shares.fold(0, (a, x) => a + x.totalPaise), 128600);
    });

    test('the payment differs from the bill: the difference is yours', () {
      final t = chaiKona();
      final r = splitShares(t.bill!, t.split!, totalPaise: 140000);
      expect(r.of('riya').totalPaise, 50600);
      expect(r.of(me).totalPaise, 39600 + 1400);
    });

    test('by units: 1 of 3 coffees', () {
      final t = chaiKona();
      t.split!.assign[1] = {me: 1, 'riya': 2};
      final r = splitShares(t.bill!, t.split!);
      expect(r.of('riya').itemsPaise, 24000 + 32000 + 6000);
      expect(r.of('kabir').itemsPaise, 6000 + 22000);
    });

    test('charge rules: equally, and only me (a tip)', () {
      final t = chaiKona();
      t.bill!.charges
        ..clear()
        ..addAll([
          TxnCharge(
            label: 'Packaging',
            amountPaise: 3000,
            rule: ShareRule.equal,
          ),
          TxnCharge(label: 'Tip', amountPaise: 5000, rule: ShareRule.payer),
        ]);
      final r = splitShares(t.bill!, t.split!);
      expect(r.of('riya').chargesPaise, 1000);
      expect(r.of('kabir').chargesPaise, 1000);
      expect(r.of(me).chargesPaise, 6000);
    });

    test('unassigned items are counted, and nothing goes to you yet', () {
      final t = chaiKona();
      t.split!.assign[4] = {};
      final r = splitShares(t.bill!, t.split!);
      expect(r.complete, isFalse);
      expect(r.unassignedPaise, 14000);
      expect(r.unassignedCount, 1);
    });
  });

  test(
    'a transaction with a bill and a split survives the JSON round trip',
    () {
      final t = chaiKona()
        ..bill!.imagePath = '/x/ck.jpg'
        ..bill!.charges.first.rule = ShareRule.equal
        ..split!.settled.add('riya');
      final back = Txn.fromJson(t.toJson());
      expect(back.bill!.imagePath, '/x/ck.jpg');
      expect(back.bill!.items[1].qty, 3);
      expect(back.bill!.charges.first.rule, ShareRule.equal);
      expect(back.split!.assign[1], {me: 1, 'riya': 1, 'kabir': 1});
      expect(back.split!.locked, isTrue);
      expect(
        splitShares(back.bill!, back.split!).of('riya').totalPaise,
        splitShares(t.bill!, t.split!).of('riya').totalPaise,
      );
    },
  );
}
