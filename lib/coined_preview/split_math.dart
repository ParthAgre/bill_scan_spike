// Pure Dart. Turns a bill's items, charges and who-had-what into each
// person's share, exact to the paisa. The design's rule: leftover paise go to
// the payer, so the shares always add up to the bill.

import 'ledger.dart';

class PersonShare {
  PersonShare(this.personId);
  final String personId;

  /// What they had, before tax and charges.
  int itemsPaise = 0;
  int chargesPaise = 0;

  /// Items they had (an item shared by three counts once for each).
  int itemCount = 0;
  int get totalPaise => itemsPaise + chargesPaise;
}

class SplitResult {
  SplitResult(this.shares, this.unassignedPaise, this.unassignedCount);

  /// One per person in the split, in the split's order.
  final List<PersonShare> shares;

  /// Items nobody has yet (their charges are left out too).
  final int unassignedPaise;
  final int unassignedCount;
  bool get complete => unassignedCount == 0;

  PersonShare of(String id) => shares.firstWhere((s) => s.personId == id);
}

/// Shares for [split] of [bill]. Worked in thousandths of a paisa, each
/// share rounded to the nearest paisa; [payer] takes the paisa or two left
/// over once every item has someone, so the shares add up to the bill.
SplitResult splitShares(TxnBill bill, TxnSplit split, {String payer = me}) {
  final ids = split.people;
  final shares = {for (final id in ids) id: PersonShare(id)};
  final itemsMilli = {for (final id in ids) id: 0};
  final chargesMilli = {for (final id in ids) id: 0};
  var unAmt = 0, unCount = 0;

  // Items: each person's units of the item's amount.
  for (var i = 0; i < bill.items.length; i++) {
    final item = bill.items[i];
    final w = i < split.assign.length ? split.assign[i] : const <String, int>{};
    final units = {
      for (final e in w.entries)
        if (e.value > 0 && shares.containsKey(e.key)) e.key: e.value,
    };
    final total = units.values.fold(0, (s, u) => s + u);
    if (total == 0) {
      unAmt += item.amountPaise;
      unCount++;
      continue;
    }
    for (final e in units.entries) {
      itemsMilli[e.key] =
          itemsMilli[e.key]! + item.amountPaise * 1000 * e.value ~/ total;
      shares[e.key]!.itemCount += 1;
    }
  }

  // Charges, each by its rule, over the items assigned so far.
  final assigned = itemsMilli.values.fold(0, (s, m) => s + m);
  final inSplit = [
    for (final id in ids)
      if (itemsMilli[id]! > 0) id,
  ];
  for (final c in bill.charges.where((c) => !c.included)) {
    final milli = c.amountPaise * 1000;
    switch (c.rule) {
      case ShareRule.payer:
        if (chargesMilli.containsKey(payer)) {
          chargesMilli[payer] = chargesMilli[payer]! + milli;
        }
      case ShareRule.equal:
        for (final id in inSplit) {
          chargesMilli[id] = chargesMilli[id]! + milli ~/ inSplit.length;
        }
      case ShareRule.proportional:
        if (assigned == 0) break;
        for (final id in ids) {
          chargesMilli[id] =
              chargesMilli[id]! + milli * itemsMilli[id]! ~/ assigned;
        }
    }
  }

  for (final id in ids) {
    final items = _round(itemsMilli[id]!);
    shares[id]!
      ..itemsPaise = items
      ..chargesPaise = _round(itemsMilli[id]! + chargesMilli[id]!) - items;
  }

  // Leftover paise to the payer, so the shares add up to the bill exactly.
  if (unCount == 0 && shares.containsKey(payer)) {
    final sum = shares.values.fold(0, (s, p) => s + p.totalPaise);
    shares[payer]!.chargesPaise += bill.totalPaise - sum;
  }
  return SplitResult([for (final id in ids) shares[id]!], unAmt, unCount);
}

/// Thousandths of a paisa to the nearest paisa (half away from zero).
int _round(int milli) =>
    milli >= 0 ? (milli + 500) ~/ 1000 : -((-milli + 500) ~/ 1000);
