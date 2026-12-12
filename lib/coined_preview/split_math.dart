// Pure Dart. Turns a bill's items, charges and who-had-what into each
// person's share, in whole paise, adding up exactly to the payment (split
// form v3 spec, 12 Dec 2026):
//
// 1. Plain item (quantity 1) with n people: amount ÷ n each.
// 2. Quantity item: a person with k of q units pays k/q of the amount.
//    In both, leftover paise go one at a time: payer first, then people in
//    the split's order.
// 3. Charges: proportional (default) by each person's item subtotal, with
//    largest remainder so the parts add up to the charge; equal across the
//    people who had something; payer: all to the payer.
// 4. Any difference left between the shares and the payment (bill total ≠
//    amount paid) goes to the payer.
// 5. Valid when every item and every unit has someone and someone other
//    than the payer has a non-zero share.

import 'ledger.dart';

class PersonShare {
  PersonShare(this.personId);
  final String personId;

  /// What they had, before tax and charges.
  int itemsPaise = 0;

  /// Their part of the tax and charges (and of any final difference).
  int chargesPaise = 0;

  /// Items they had (an item shared by three counts once for each).
  int itemCount = 0;
  int get totalPaise => itemsPaise + chargesPaise;
}

class SplitResult {
  SplitResult(
    this.shares,
    this.unassignedPaise,
    this.unassignedCount, {
    required this.payer,
  });

  /// One per person in the split, in the split's order.
  final List<PersonShare> shares;

  /// Money on items (or units) nobody has yet; their charges are left out.
  final int unassignedPaise;

  /// Items with nobody, or with units still to give out.
  final int unassignedCount;
  final String payer;

  bool get complete => unassignedCount == 0;

  /// Someone other than the payer has a non-zero share.
  bool get hasOthers =>
      shares.any((s) => s.personId != payer && s.totalPaise != 0);

  /// Save is allowed.
  bool get valid => complete && hasOthers;

  PersonShare of(String id) => shares.firstWhere((s) => s.personId == id);
}

/// Shares for [split] of [bill]. [totalPaise] is the payment (default: the
/// bill's total); once everything is assigned, the shares add up to it.
SplitResult splitShares(
  TxnBill bill,
  TxnSplit split, {
  String payer = me,
  int? totalPaise,
}) {
  final ids = split.people;
  final shares = {for (final id in ids) id: PersonShare(id)};
  // Leftover order: payer first, then the split's order.
  final order = [
    if (shares.containsKey(payer)) payer,
    for (final id in ids)
      if (id != payer) id,
  ];
  var unAmt = 0, unCount = 0;

  for (var i = 0; i < bill.items.length; i++) {
    final item = bill.items[i];
    final w = i < split.assign.length ? split.assign[i] : const <String, int>{};
    final units = {
      for (final id in order)
        if ((w[id] ?? 0) > 0) id: w[id]!,
    };
    final given = units.values.fold(0, (s, u) => s + u);
    if (given == 0) {
      unAmt += item.amountPaise;
      unCount++;
      continue;
    }
    final Map<String, int> parts;
    if (item.qty > 1) {
      if (given < item.qty) {
        // Units still to give out: each pays for theirs (rounded down); the
        // rest has no one yet.
        parts = {
          for (final e in units.entries)
            e.key: item.amountPaise * e.value ~/ item.qty,
        };
        unAmt += item.amountPaise - parts.values.fold(0, (s, p) => s + p);
        unCount++;
      } else {
        parts = _byWeight(item.amountPaise, units);
      }
    } else {
      parts = _byWeight(item.amountPaise, {for (final id in units.keys) id: 1});
    }
    for (final e in parts.entries) {
      shares[e.key]!
        ..itemsPaise += e.value
        ..itemCount += 1;
    }
  }

  // Proportional charges are worked over all items: money nobody has yet
  // keeps its part of the charges back (as in the design) until it's given
  // out, instead of loading it onto the people assigned so far.
  const nobody = '\u0000unassigned';
  final subtotals = {
    for (final id in order) id: shares[id]!.itemsPaise,
    if (unAmt > 0) nobody: unAmt,
  };
  final had = {
    for (final id in order)
      if (subtotals[id]! > 0) id: 1,
  };
  for (final c in bill.charges.where((c) => !c.included)) {
    final Map<String, int> parts = switch (c.rule) {
      ShareRule.payer =>
        shares.containsKey(payer) ? {payer: c.amountPaise} : const {},
      ShareRule.equal => had.isEmpty ? const {} : _byWeight(c.amountPaise, had),
      ShareRule.proportional =>
        had.isEmpty ? const {} : _largestRemainder(c.amountPaise, subtotals),
    };
    for (final e in parts.entries) {
      if (e.key == nobody) continue;
      shares[e.key]!.chargesPaise += e.value;
    }
  }

  // Final reconcile: the difference to the payment goes to the payer.
  if (unCount == 0 && shares.containsKey(payer)) {
    final sum = shares.values.fold(0, (s, p) => s + p.totalPaise);
    shares[payer]!.chargesPaise += (totalPaise ?? bill.totalPaise) - sum;
  }
  return SplitResult(
    [for (final id in ids) shares[id]!],
    unAmt,
    unCount,
    payer: payer,
  );
}

/// [amount] by whole-number [weights]: each gets amount × w ÷ W rounded
/// down, then the leftover paise one at a time in the map's order. Works for
/// negative amounts (a discount) too.
Map<String, int> _byWeight(int amount, Map<String, int> weights) {
  final total = weights.values.fold(0, (s, w) => s + w);
  final sign = amount < 0 ? -1 : 1;
  final abs = amount.abs();
  final out = {for (final e in weights.entries) e.key: abs * e.value ~/ total};
  var left = abs - out.values.fold(0, (s, p) => s + p);
  while (left > 0) {
    for (final id in weights.keys) {
      if (left == 0) break;
      if (weights[id]! == 0) continue;
      out[id] = out[id]! + 1;
      left--;
    }
  }
  return {for (final e in out.entries) e.key: e.value * sign};
}

/// [amount] in proportion to [basis], by largest remainder: everyone gets
/// their share rounded down, then the leftover paise go to the largest
/// remainders (ties in the map's order). Negative amounts work too.
Map<String, int> _largestRemainder(int amount, Map<String, int> basis) {
  final total = basis.values.fold(0, (s, b) => s + b);
  final sign = amount < 0 ? -1 : 1;
  final abs = amount.abs();
  final out = <String, int>{};
  final rem = <String, int>{};
  for (final e in basis.entries) {
    out[e.key] = abs * e.value ~/ total;
    rem[e.key] = abs * e.value % total;
  }
  var left = abs - out.values.fold(0, (s, p) => s + p);
  final keys = basis.keys.toList();
  final byRem = [...keys]
    ..sort((a, b) {
      final c = rem[b]!.compareTo(rem[a]!);
      return c != 0 ? c : keys.indexOf(a).compareTo(keys.indexOf(b));
    });
  for (final id in byRem) {
    if (left == 0) break;
    out[id] = out[id]! + 1;
    left--;
  }
  return {for (final e in out.entries) e.key: e.value * sign};
}
