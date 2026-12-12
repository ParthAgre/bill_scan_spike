import 'package:flutter/material.dart';

import 'bill_draft.dart';
import 'coined_ui.dart';
import 'ledger.dart';
import 'ledger_store.dart';
import 'split_math.dart';

/// Split form v3 ("coined. · Split by items", 12 Dec 2026): everything starts
/// as yours; each item has name chips (two or three names share it equally)
/// or, for a quantity, a − / + row per person; a note line says what's
/// happening; the pinned bar shows each person's total. Save stays off until
/// every item and unit has someone and someone else is on the bill.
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

  /// An existing split reloads its assignments; a new one starts all yours.
  late final List<Map<String, int>> _assign = [
    for (var i = 0; i < bill.items.length; i++)
      if (txn.split != null && i < txn.split!.assign.length)
        {...txn.split!.assign[i]}
      else
        {me: bill.items[i].qty},
  ];

  TxnSplit get _split => TxnSplit(
    people: _people,
    assign: _assign,
    settled: txn.split?.settled ?? {},
  );

  String _name(String id) => LedgerStore.person(id).name;

  Widget _avatar(String id, double size) {
    final (bg, fg) = personColors(id);
    return InitialAvatar(
      initial: LedgerStore.person(id).initial,
      bg: bg,
      fg: fg,
      size: size,
    );
  }

  // ------------------------------------------------------------- actions

  void _toggle(int i, String p) => setState(() {
    final w = _assign[i];
    if ((w[p] ?? 0) > 0) {
      w.remove(p);
    } else {
      w[p] = 1;
    }
  });

  void _step(int i, String p, int by) => setState(() {
    final w = _assign[i];
    final n = (w[p] ?? 0) + by;
    if (n <= 0) {
      w.remove(p);
    } else {
      w[p] = n;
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
              minTileHeight: 56,
              leading: _avatar(p.id, 40),
              title: Text(p.name, style: CoinedText.subheading),
              onTap: () => Navigator.of(c).pop(p.id),
            ),
        ],
      ),
    );
    if (id != null) setState(() => _people.add(id));
  }

  Future<void> _removePerson(String p) async {
    final ok = await showCoinedSheet<bool>(
      context,
      (c, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Take ${_name(p)} off this split?', style: CoinedText.title),
          const SizedBox(height: 4),
          const Text(
            'Items only they had go back to having no one.',
            style: CoinedText.bodySoft,
          ),
          const SizedBox(height: 16),
          CoinedButton(
            label: 'Take ${_name(p)} off',
            danger: true,
            onPressed: () => Navigator.of(c).pop(true),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _people.remove(p);
      for (final w in _assign) {
        w.remove(p);
      }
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
            '${charge.label} · ${formatRupees(charge.amountPaise)}',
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
            'Same amount for everyone who had something. Good for delivery '
                'or packaging fees.',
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

  /// "Change ›": the charges, each with its rule; tap one to change it.
  Future<void> _charges() async {
    final charges = bill.charges.where((c) => !c.included).toList();
    if (charges.length == 1) return _chargeRule(charges.single);
    final pick = await showCoinedSheet<TxnCharge>(
      context,
      (c, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Tax & charges', style: CoinedText.title),
          const SizedBox(height: 4),
          const Text(
            'Tap a charge to choose how it\'s shared.',
            style: CoinedText.bodySoft,
          ),
          const SizedBox(height: 8),
          for (final ch in charges)
            ListTile(
              contentPadding: EdgeInsets.zero,
              minTileHeight: 56,
              title: Text(ch.label, style: CoinedText.subheading),
              subtitle: Text(_ruleText(ch.rule), style: CoinedText.bodySoft),
              trailing: Text(
                '${formatRupees(ch.amountPaise)} ›',
                style: CoinedText.body.copyWith(
                  fontWeight: FontWeight.w700,
                  color: CoinedColors.violetText,
                ),
              ),
              onTap: () => Navigator.of(c).pop(ch),
            ),
        ],
      ),
    );
    if (pick != null) await _chargeRule(pick);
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

  // --------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final result = splitShares(bill, _split, totalPaise: txn.amountPaise);
    final locked = txn.split?.locked ?? false;
    final charges = bill.charges.where((c) => !c.included).toList();
    return CoinedPage(
      title: 'Split ${formatRupees(txn.amountPaise)}',
      subtitle: '${txn.merchant} · Paid by you',
      bottom: _summaryBar(result, locked),
      children: [
        _modeToggle(),
        const SizedBox(height: 14),
        if (locked) ...[
          const CoinedNotice(
            icon: Icons.lock_outline_rounded,
            text:
                'Someone has paid back, so the items and who had what are '
                'locked.',
          ),
          const SizedBox(height: 12),
        ],
        _whosIn(locked),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 14, 4, 8),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: 'Everything starts as '),
                TextSpan(
                  text: 'yours',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: CoinedColors.ink,
                  ),
                ),
                TextSpan(
                  text:
                      '. Tap a name on an item to add them. Two or three '
                      'names share it equally.',
                ),
              ],
            ),
            style: CoinedText.bodySoft,
          ),
        ),
        for (var i = 0; i < bill.items.length; i++) ...[
          _itemCard(i, locked),
          const SizedBox(height: 10),
        ],
        if (charges.isNotEmpty) _chargesRow(charges, locked),
      ],
    );
  }

  /// EVEN / EXACT / ITEMS. Only ITEMS is built in this test app.
  Widget _modeToggle() {
    Widget seg(String label, bool on) => Expanded(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: on,
        button: true,
        child: GestureDetector(
          onTap: on
              ? null
              : () => ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Even and exact are coined.\'s splits today; this test '
                      'app has split by items only.',
                    ),
                  ),
                ),
          child: Container(
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? CoinedColors.violet : null,
              borderRadius: BorderRadius.circular(999),
              boxShadow: on ? CoinedShadow.glow : null,
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                letterSpacing: 0.5,
                fontWeight: on ? FontWeight.w800 : FontWeight.w700,
                color: on ? CoinedColors.white : CoinedColors.inkSoft,
              ),
            ),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: CoinedColors.lilacTint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          seg('EVEN', false),
          const SizedBox(width: 4),
          seg('EXACT', false),
          const SizedBox(width: 4),
          seg('ITEMS', true),
        ],
      ),
    );
  }

  Widget _whosIn(bool locked) => Wrap(
    spacing: 8,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      const Padding(
        padding: EdgeInsets.only(right: 4),
        child: Text(
          'WHO\'S IN',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
            color: CoinedColors.inkSoft,
          ),
        ),
      ),
      for (final p in _people)
        Semantics(
          button: p != me && !locked,
          label: p == me ? 'You' : '${_name(p)}. Tap to take off the split.',
          excludeSemantics: true,
          child: GestureDetector(
            onTap: p == me || locked ? null : () => _removePerson(p),
            child: Container(
              height: 36,
              padding: const EdgeInsets.fromLTRB(4, 0, 12, 0),
              decoration: BoxDecoration(
                color: CoinedColors.white,
                borderRadius: BorderRadius.circular(999),
                boxShadow: CoinedShadow.card,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _avatar(p, 28),
                  const SizedBox(width: 6),
                  Text(
                    _name(p),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: CoinedColors.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      if (!locked && _people.length <= LedgerStore.friends.length)
        Semantics(
          button: true,
          label: 'Add a person',
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: _addPerson,
            child: CustomPaint(
              painter: _DashedPill(),
              // Sized by its label (13 px text + 13 px padding = 44 dp);
              // an alignment would stretch it across the row.
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                child: const Text(
                  '+ Add',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: CoinedColors.violetText,
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  /// "Yours", "Riya's", "Shared ÷ 3 · ₹60 each", "No one yet. Tap a name.",
  /// "1 of 3 still to give out", "You 1 (₹160) · Riya 2 (₹320)". The bool
  /// says the item still needs someone.
  (String, bool) _note(int i) {
    final item = bill.items[i];
    final w = _assign[i];
    final ids = [
      for (final p in _people)
        if ((w[p] ?? 0) > 0) p,
    ];
    if (item.qty > 1) {
      final used = ids.fold(0, (s, p) => s + w[p]!);
      if (used < item.qty) {
        return ('${item.qty - used} of ${item.qty} still to give out', true);
      }
      return (
        ids
            .map(
              (p) =>
                  '${_name(p)} ${w[p]} '
                  '(${formatRupees(item.amountPaise * w[p]! ~/ item.qty)})',
            )
            .join(' · '),
        false,
      );
    }
    if (ids.isEmpty) return ('No one yet. Tap a name.', true);
    if (ids.length == 1) {
      return (ids.single == me ? 'Yours' : '${_name(ids.single)}\'s', false);
    }
    final each = (item.amountPaise + ids.length ~/ 2) ~/ ids.length;
    return ('Shared ÷ ${ids.length} · ${formatRupees(each)} each', false);
  }

  Widget _itemCard(int i, bool locked) {
    final item = bill.items[i];
    final (note, needs) = _note(i);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: CoinedColors.white,
        borderRadius: BorderRadius.circular(CoinedRadius.md),
        border: needs
            ? Border.all(color: CoinedColors.warningText, width: 2)
            : null,
        boxShadow: needs ? null : CoinedShadow.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: item.name),
                      if (item.qty > 1)
                        TextSpan(
                          text:
                              ' × ${item.qty} · '
                              '${formatRupees(item.amountPaise ~/ item.qty)} each',
                          style: const TextStyle(
                            fontWeight: FontWeight.w500,
                            color: CoinedColors.inkSoft,
                          ),
                        ),
                    ],
                  ),
                  style: CoinedText.subheading,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatRupees(item.amountPaise),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: CoinedColors.ink,
                ),
              ),
            ],
          ),
          if (item.qty > 1) _unitRows(i, locked) else _chips(i, locked),
          const SizedBox(height: 8),
          Text(
            note,
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              fontWeight: needs ? FontWeight.w700 : FontWeight.w400,
              color: needs ? CoinedColors.warningText : CoinedColors.inkSoft,
            ),
          ),
        ],
      ),
    );
  }

  /// A plain item: one chip per person, equal width, tap to add or remove.
  Widget _chips(int i, bool locked) {
    final w = _assign[i];
    final item = bill.items[i];
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Semantics(
        container: true,
        label: 'Who had ${item.name}',
        child: Row(
          children: [
            for (final p in _people) ...[
              Expanded(child: _chip(i, p, (w[p] ?? 0) > 0, locked)),
              if (p != _people.last) const SizedBox(width: 8),
            ],
          ],
        ),
      ),
    );
  }

  Widget _chip(int i, String p, bool on, bool locked) {
    final (bg, fg) = personColors(p);
    final isMe = p == me;
    return Semantics(
      button: true,
      toggled: on,
      label: _name(p),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: locked ? null : () => _toggle(i, p),
        child: Container(
          height: 44,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: on ? (isMe ? CoinedColors.violet : bg) : CoinedColors.white,
            borderRadius: BorderRadius.circular(999),
            border: on
                ? (isMe
                      ? null
                      : Border.all(color: CoinedColors.violet, width: 2))
                : Border.all(color: CoinedColors.lilac, width: 1.5),
            boxShadow: on && isMe ? CoinedShadow.glow : null,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${on ? '✓ ' : ''}${_name(p)}',
              maxLines: 1,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: on
                    ? (isMe ? CoinedColors.white : fg)
                    : CoinedColors.inkSoft,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A quantity item: a − / + row per person.
  Widget _unitRows(int i, bool locked) {
    final w = _assign[i];
    final item = bill.items[i];
    final used = _people.fold(0, (s, p) => s + (w[p] ?? 0));
    Widget step(String label, String text, VoidCallback? onTap) => Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: CoinedColors.lilacTint,
            shape: BoxShape.circle,
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: onTap == null
                  ? CoinedColors.lilacRing
                  : CoinedColors.violetText,
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        container: true,
        label: 'How many ${item.name} each',
        child: Column(
          children: [
            for (final p in _people)
              Container(
                constraints: const BoxConstraints(minHeight: 48),
                decoration: BoxDecoration(
                  border: p == _people.first
                      ? null
                      : const Border(top: BorderSide(color: CoinedColors.line)),
                ),
                child: Row(
                  children: [
                    _avatar(p, 28),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(_name(p), style: CoinedText.subheading),
                    ),
                    step(
                      'One less for ${_name(p)}',
                      '−',
                      !locked && (w[p] ?? 0) > 0 ? () => _step(i, p, -1) : null,
                    ),
                    SizedBox(
                      width: 28,
                      child: Text(
                        '${w[p] ?? 0}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: CoinedColors.ink,
                        ),
                      ),
                    ),
                    step(
                      'One more for ${_name(p)}',
                      '+',
                      !locked && used < item.qty ? () => _step(i, p, 1) : null,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chargesRow(List<TxnCharge> charges, bool locked) {
    final sum = charges.fold(0, (s, c) => s + c.amountPaise);
    final rules = charges.map((c) => c.rule).toSet();
    final how = rules.length > 1
        ? 'Each charge has its own rule'
        : switch (rules.single) {
            ShareRule.proportional => 'Shared by what each person had',
            ShareRule.equal => 'Shared equally',
            ShareRule.payer => 'Paid by you',
          };
    return Material(
      color: CoinedColors.white,
      borderRadius: BorderRadius.circular(CoinedRadius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(CoinedRadius.md),
        onTap: locked ? null : _charges,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tax & charges · ${formatRupees(sum)}',
                      style: CoinedText.subheading,
                    ),
                    Text(
                      how,
                      style: const TextStyle(
                        fontSize: 12,
                        color: CoinedColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
              if (!locked)
                const Text(
                  'Change ›',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: CoinedColors.violetText,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryBar(SplitResult r, bool locked) {
    final owes = [
      for (final s in r.shares)
        if (s.personId != me && s.totalPaise != 0)
          '${_name(s.personId)} owes you ${formatRupees(s.totalPaise)}',
    ];
    final (status, color) = !r.complete
        ? (
            '${formatRupees(r.unassignedPaise)} has no one yet · '
                '${r.unassignedCount} item${r.unassignedCount == 1 ? '' : 's'}',
            CoinedColors.warningText,
          )
        : !r.hasOthers
        ? (
            'All yours so far. Tap a name on an item to add someone.',
            CoinedColors.inkSoft,
          )
        : (owes.join(' · '), CoinedColors.successText);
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
                      color: s.totalPaise != 0
                          ? CoinedColors.lilacTint
                          : CoinedColors.selectedFill,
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
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: s.totalPaise != 0
                                    ? CoinedColors.ink
                                    : CoinedColors.inkSoft,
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
              color: color,
            ),
          ),
          const SizedBox(height: 10),
          CoinedButton(
            label: 'Save split',
            onPressed: r.valid && !locked ? _save : null,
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

/// The dashed outline of the "+ Add" pill.
class _DashedPill extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = CoinedColors.lilacRing
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(size.height / 2),
        ),
      );
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 8) {
        canvas.drawPath(m.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedPill old) => false;
}
