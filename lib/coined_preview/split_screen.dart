import 'package:flutter/material.dart';

import 'bill_draft.dart';
import 'bill_items_screen.dart';
import 'coined_ui.dart';
import 'ledger.dart';
import 'ledger_store.dart';
import 'split_math.dart';

/// "Split form v2 · pick a person, pinned summary": pick a person, tap their
/// items; ticking two or three people shares an item equally, "Split by
/// units" gives out a quantity; each charge has a sharing rule. Save stays
/// off until every item has someone; "Rest is mine" gives you the leftovers.
class SplitScreen extends StatefulWidget {
  const SplitScreen({super.key, required this.txn});
  final Txn txn;

  @override
  State<SplitScreen> createState() => _SplitScreenState();
}

class _SplitScreenState extends State<SplitScreen> {
  Txn get txn => widget.txn;
  TxnBill get bill => txn.bill!;

  late final List<String> _people = [
    ...txn.split?.people ?? [me],
  ];
  late final List<Map<String, int>> _assign = [
    for (var i = 0; i < bill.items.length; i++)
      {...?(i < (txn.split?.assign.length ?? 0) ? txn.split!.assign[i] : null)},
  ];
  late String _who = _people.firstWhere((p) => p != me, orElse: () => me);

  TxnSplit get _split => TxnSplit(
    people: _people,
    assign: _assign,
    settled: txn.split?.settled ?? {},
  );

  String _name(String id) => LedgerStore.person(id).name;

  Widget _avatar(String id, double size, {bool ring = false}) {
    final (bg, fg) = personColors(id);
    return Container(
      decoration: ring
          ? BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: CoinedColors.white, width: 2),
            )
          : null,
      child: InitialAvatar(
        initial: LedgerStore.person(id).initial,
        bg: bg,
        fg: fg,
        // The ring sits inside [size], so stacked avatars aren't clipped.
        size: ring ? size - 4 : size,
      ),
    );
  }

  void _toggle(int i) {
    setState(() {
      final w = _assign[i];
      if ((w[_who] ?? 0) > 0) {
        w.remove(_who);
      } else {
        // Back to an equal share if the item had been split by units.
        if (w.values.any((u) => u > 1)) w.updateAll((_, _) => 1);
        w[_who] = 1;
      }
    });
  }

  void _restIsMine() => setState(() {
    for (final w in _assign) {
      if (w.values.every((u) => u == 0)) w[me] = 1;
    }
  });

  Future<void> _addPerson() async {
    final left = LedgerStore.friends
        .where((p) => !_people.contains(p.id))
        .toList();
    if (left.isEmpty) return;
    final id = await showCoinedSheet<String>(
      context,
      (c, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Add a person', style: CoinedText.title),
          const SizedBox(height: 4),
          const Text(
            'From your coined. friends (sample people in this test app).',
            style: CoinedText.bodySoft,
          ),
          const SizedBox(height: 12),
          for (final p in left)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: _avatar(p.id, 40),
              title: Text(p.name, style: CoinedText.subheading),
              onTap: () => Navigator.of(c).pop(p.id),
            ),
        ],
      ),
    );
    if (id == null) return;
    setState(() {
      _people.add(id);
      _who = id;
    });
  }

  Future<void> _units(int i) async {
    final item = bill.items[i];
    final n = {for (final p in _people) p: _assign[i][p] ?? 0};
    // Ticked people start with one unit each.
    final used0 = n.values.fold(0, (s, u) => s + u);
    if (used0 > item.qty) n.updateAll((_, _) => 0);
    final each = item.amountPaise ~/ item.qty;
    final done = await showCoinedSheet<bool>(context, (c, set) {
      final used = n.values.fold(0, (s, u) => s + u);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${item.name} × ${item.qty}', style: CoinedText.title),
          const SizedBox(height: 4),
          Text(
            '${formatRupees(each)} each · ${formatRupees(item.amountPaise)} '
            'in all. Who had how many?',
            style: CoinedText.bodySoft,
          ),
          const SizedBox(height: 12),
          for (final p in _people)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  _avatar(p, 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_name(p), style: CoinedText.subheading),
                        Text(
                          n[p]! == 0
                              ? 'None'
                              : '${n[p]} × ${formatRupees(each)} = '
                                    '${formatRupees(each * n[p]!)}',
                          style: CoinedText.bodySoft,
                        ),
                      ],
                    ),
                  ),
                  IconButton.outlined(
                    tooltip: 'One less for ${_name(p)}',
                    onPressed: n[p]! > 0
                        ? () => set(() => n[p] = n[p]! - 1)
                        : null,
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  SizedBox(
                    width: 32,
                    child: Text(
                      '${n[p]}',
                      textAlign: TextAlign.center,
                      style: CoinedText.title.copyWith(fontSize: 20),
                    ),
                  ),
                  IconButton.outlined(
                    tooltip: 'One more for ${_name(p)}',
                    onPressed: used < item.qty
                        ? () => set(() => n[p] = n[p]! + 1)
                        : null,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: used == item.qty
                  ? CoinedColors.lilacTint
                  : CoinedColors.warningSoft,
              borderRadius: BorderRadius.circular(CoinedRadius.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$used of ${item.qty} assigned',
                  style: CoinedText.subheading,
                ),
                Text(
                  used == item.qty
                      ? 'Each pays for what they had.'
                      : '${item.qty - used} still to give to someone',
                  style: CoinedText.body,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          CoinedButton(
            label: 'Done',
            onPressed: used == item.qty
                ? () => Navigator.of(c).pop(true)
                : null,
          ),
          const SizedBox(height: 8),
          const Text(
            'Splitting a shared plate instead? Close this and tick everyone.',
            textAlign: TextAlign.center,
            style: CoinedText.label,
          ),
        ],
      );
    });
    if (done != true) return;
    setState(() {
      _assign[i]
        ..clear()
        ..addAll({
          for (final e in n.entries)
            if (e.value > 0) e.key: e.value,
        });
    });
  }

  Future<void> _chargeRule(TxnCharge charge) async {
    var pick = charge.rule;
    var all = false;
    String result(ShareRule rule) {
      final old = charge.rule;
      charge.rule = rule;
      final r = splitShares(
        TxnBill(readAt: bill.readAt, items: bill.items, charges: [charge]),
        _split,
      );
      charge.rule = old;
      final parts = [
        for (final s in r.shares)
          if (s.chargesPaise != 0)
            '${_name(s.personId)} ${formatRupees(s.chargesPaise)}',
      ];
      return parts.isEmpty ? 'Assign items first' : parts.join(' · ');
    }

    final ok = await showCoinedSheet<bool>(context, (c, set) {
      Widget option(ShareRule rule, String title, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: CoinedOption(
          selected: pick == rule,
          title: title,
          text: text,
          extra: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              result(rule),
              style: CoinedText.body.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          onTap: () => set(() => pick = rule),
        ),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${charge.label} · ${formatRupees(charge.amountPaise, decimals: charge.amountPaise % 100 != 0)}',
            style: CoinedText.title,
          ),
          const SizedBox(height: 4),
          const Text('How should this be shared?', style: CoinedText.bodySoft),
          const SizedBox(height: 16),
          option(
            ShareRule.proportional,
            'In proportion',
            'Each person pays the same share on what they had. Default for '
                'tax and service charge.',
          ),
          option(
            ShareRule.equal,
            'Equally',
            'Same amount for everyone in the split. Good for delivery or '
                'packaging fees.',
          ),
          option(
            ShareRule.payer,
            'Only me',
            'You pay all of it, for example a tip you chose to add.',
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: all,
            onChanged: (v) => set(() => all = v ?? false),
            title: const Text(
              'Use this for every charge on this bill',
              style: CoinedText.body,
            ),
          ),
          const SizedBox(height: 8),
          CoinedButton(
            label: 'Done',
            onPressed: () => Navigator.of(c).pop(true),
          ),
        ],
      );
    });
    if (ok != true) return;
    setState(() {
      for (final ch in all ? bill.charges : [charge]) {
        ch.rule = pick;
      }
    });
  }

  Future<void> _save() async {
    // People with nothing are left out (you always stay).
    final keep = [
      for (final p in _people)
        if (p == me || _assign.any((w) => (w[p] ?? 0) > 0)) p,
    ];
    txn.split = TxnSplit(
      people: keep,
      assign: _assign,
      settled: txn.split?.settled ?? {},
    );
    await LedgerStore.instance.save();
    if (mounted) Navigator.of(context).pop('Split saved.');
  }

  Future<void> _editItems() async {
    await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => BillItemsScreen(
          read: ReadBill(
            bill: bill.copy(),
            merchant: txn.merchant,
            date: txn.at,
            totalPaise: txn.amountPaise,
          ),
          txn: txn,
          editing: true,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      while (_assign.length < bill.items.length) {
        _assign.add({});
      }
      while (_assign.length > bill.items.length) {
        _assign.removeLast();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = splitShares(bill, _split);
    final locked = txn.split?.locked ?? false;
    return CoinedPage(
      title: 'Split ${formatRupees(txn.amountPaise)}',
      subtitle: '${txn.merchant} · Paid by you',
      bottom: _summaryBar(result, locked),
      children: [
        CoinedSegmented(
          labels: const ['Even', 'Exact', 'Items'],
          selected: 2,
          onChanged: (i) {
            if (i != 2) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Even and exact are coined.\'s splits today; this test '
                    'app has split by items only.',
                  ),
                ),
              );
            }
          },
        ),
        const SizedBox(height: 12),
        CoinedCard(
          padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
          child: Row(
            children: [
              const Icon(
                Icons.receipt_long_rounded,
                color: CoinedColors.violet,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${bill.items.length} items from your bill\n',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      TextSpan(
                        text: bill.scanned
                            ? 'Scanned · photo kept on this phone'
                            : 'Typed',
                        style: const TextStyle(color: CoinedColors.inkSoft),
                      ),
                    ],
                  ),
                  style: CoinedText.body,
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: CoinedColors.violetText,
                ),
                onPressed: locked ? null : _editItems,
                child: const Text('Edit items'),
              ),
            ],
          ),
        ),
        if (locked) ...[
          const SizedBox(height: 12),
          const CoinedNotice(
            icon: Icons.lock_outline_rounded,
            text:
                'Someone has paid back, so the items and who had what are '
                'locked.',
          ),
        ],
        const SectionLabel('1 · Pick a person'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in _people) _personChip(p),
            if (_people.length <= LedgerStore.friends.length)
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  shape: const StadiumBorder(),
                  side: const BorderSide(color: CoinedColors.lilacRing),
                  foregroundColor: CoinedColors.violetText,
                ),
                onPressed: locked ? null : _addPerson,
                child: const Text(
                  '+ Add',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ),
        SectionLabel(
          '2 · Tap ${_who == me ? 'your' : '${_name(_who)}\'s'} items',
        ),
        CoinedCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < bill.items.length; i++) _itemRow(i, locked),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(
            'Tap again to take it off. Ticking two or three people shares the '
            'item equally. Items with a quantity can be split by units.',
            style: CoinedText.label,
          ),
        ),
        if (bill.charges.any((c) => !c.included)) ...[
          const SectionLabel('Tax & charges'),
          CoinedCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final c in bill.charges.where((c) => !c.included))
                  ListTile(
                    title: Text(c.label, style: CoinedText.subheading),
                    subtitle: Text(
                      _ruleText(c.rule),
                      style: CoinedText.bodySoft,
                    ),
                    trailing: Text(
                      '${formatRupees(c.amountPaise, decimals: c.amountPaise % 100 != 0)} ›',
                      style: CoinedText.body.copyWith(
                        fontWeight: FontWeight.w700,
                        color: CoinedColors.violetText,
                      ),
                    ),
                    onTap: locked ? null : () => _chargeRule(c),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _personChip(String p) {
    final on = p == _who;
    return Semantics(
      selected: on,
      button: true,
      child: GestureDetector(
        onTap: () => setState(() => _who = p),
        child: Container(
          height: 48,
          padding: const EdgeInsets.fromLTRB(6, 0, 16, 0),
          decoration: BoxDecoration(
            color: on ? CoinedColors.violet : CoinedColors.white,
            borderRadius: BorderRadius.circular(999),
            boxShadow: on ? CoinedShadow.glow : CoinedShadow.card,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Your own avatar is violet too: ring it so it shows on the
              // selected (violet) chip.
              on && p == me ? _avatar(p, 36, ring: true) : _avatar(p, 36),
              const SizedBox(width: 8),
              Text(
                _name(p),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: on ? CoinedColors.white : CoinedColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _itemRow(int i, bool locked) {
    final item = bill.items[i];
    final w = _assign[i];
    final ids = [
      for (final p in _people)
        if ((w[p] ?? 0) > 0) p,
    ];
    final mine = (w[_who] ?? 0) > 0;
    final byUnits = item.qty > 1 && w.values.any((u) => u > 1);
    final who = ids.isEmpty
        ? 'Not assigned yet'
        : byUnits
        ? ids.map((p) => '${_name(p)} ${w[p]}').join(' + ')
        : ids.length == _people.length && _people.length > 1
        ? 'Everyone · ${formatRupees(item.amountPaise ~/ ids.length)} each'
        : ids.map(_name).join(' + ');
    return Container(
      decoration: BoxDecoration(
        color: mine ? CoinedColors.selectedFill : null,
        border: i == 0
            ? null
            : const Border(top: BorderSide(color: CoinedColors.line)),
      ),
      child: InkWell(
        onTap: locked ? null : () => _toggle(i),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: mine ? CoinedColors.violet : CoinedColors.white,
                  borderRadius: BorderRadius.circular(7),
                  border: mine
                      ? null
                      : Border.all(color: CoinedColors.lilacRing, width: 2),
                ),
                child: mine
                    ? const Icon(
                        Icons.check_rounded,
                        size: 18,
                        color: CoinedColors.white,
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: item.name),
                          if (item.qty > 1)
                            TextSpan(
                              text: ' × ${item.qty}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                                color: CoinedColors.inkSoft,
                              ),
                            ),
                        ],
                      ),
                      style: CoinedText.subheading,
                    ),
                    Text(
                      who,
                      style: TextStyle(
                        fontSize: 12,
                        height: 16 / 12,
                        color: ids.isEmpty
                            ? CoinedColors.warningText
                            : CoinedColors.inkSoft,
                        fontWeight: ids.isEmpty
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                    if (item.qty > 1 && !locked)
                      GestureDetector(
                        onTap: () => _units(i),
                        child: const Padding(
                          padding: EdgeInsets.only(top: 4),
                          child: Text(
                            'Split by units',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: CoinedColors.violetText,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                width: 24.0 + 18 * (ids.length.clamp(1, 4) - 1),
                height: 24,
                child: Stack(
                  children: [
                    for (var k = 0; k < ids.length && k < 4; k++)
                      Positioned(
                        left: 18.0 * k,
                        child: _avatar(ids[k], 24, ring: true),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 60,
                child: Text(
                  formatRupees(item.amountPaise),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryBar(SplitResult r, bool locked) {
    final others = [
      for (final s in r.shares)
        if (s.personId != me) s,
    ];
    final status = !r.complete
        ? '${formatRupees(r.unassignedPaise)} not assigned · '
              '${r.unassignedCount} item${r.unassignedCount == 1 ? '' : 's'}'
        : others.isEmpty
        ? 'All assigned · add a person to split with'
        : 'All assigned · ${others.map((s) => '${_name(s.personId)} owes ${formatRupees(s.totalPaise)}').join(', ')}';
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: const BoxDecoration(
        color: CoinedColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Color(0x1A2E2945),
            blurRadius: 30,
            offset: Offset(0, -10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final s in r.shares) ...[
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: CoinedColors.lilacTint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        _avatar(s.personId, 24),
                        const SizedBox(width: 6),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              formatRupees(s.totalPaise),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (s != r.shares.last) const SizedBox(width: 6),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text(
            status,
            style: CoinedText.body.copyWith(
              fontWeight: FontWeight.w600,
              color: r.complete
                  ? CoinedColors.successText
                  : CoinedColors.warningText,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (!r.complete) ...[
                Expanded(
                  child: CoinedButton(
                    label: 'Rest is mine',
                    primary: false,
                    onPressed: locked ? null : _restIsMine,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: CoinedButton(
                  label: 'Save split',
                  onPressed: r.complete && !locked ? _save : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _ruleText(ShareRule r) => switch (r) {
  ShareRule.proportional => 'In proportion to what each had',
  ShareRule.equal => 'Equally',
  ShareRule.payer => 'Only me',
};
