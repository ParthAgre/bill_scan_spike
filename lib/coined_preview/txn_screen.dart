import 'dart:io';

import 'package:flutter/material.dart';

import 'bill_draft.dart';
import 'bill_flow.dart';
import 'bill_items_screen.dart';
import 'coined_ui.dart';
import 'ledger.dart';
import 'ledger_store.dart';
import 'person_screen.dart';
import 'split_math.dart';
import 'split_screen.dart';

/// The route name of the coined. Home, so a finished flow can go back to it.
const coinedHomeRoute = 'coined-home';

/// After a bill is saved: back to Home with the transaction on top (the
/// flow's screens are done), a toast with Undo, and the split if asked for.
Future<void> openTxnAfterSave(
  BuildContext context,
  Txn txn, {
  required String toast,
  Future<void> Function()? undo,
  bool thenSplit = false,
}) async {
  final nav = Navigator.of(context);
  nav.pushAndRemoveUntil(
    MaterialPageRoute(
      builder: (_) => TxnScreen(txn: txn, toast: toast, undo: undo),
    ),
    (r) => r.settings.name == coinedHomeRoute || r.isFirst,
  );
  if (thenSplit) {
    nav.push(MaterialPageRoute(builder: (_) => SplitScreen(txn: txn)));
  }
}

/// A transaction: "Add the bill" when it has none, the bill's items when it
/// has one, and the split by items when it is split.
class TxnScreen extends StatefulWidget {
  const TxnScreen({super.key, required this.txn, this.toast, this.undo});

  final Txn txn;
  final String? toast;
  final Future<void> Function()? undo;

  @override
  State<TxnScreen> createState() => _TxnScreenState();
}

class _TxnScreenState extends State<TxnScreen> {
  Txn get txn => widget.txn;
  late String? _toast = widget.toast;
  late Future<void> Function()? _undo = widget.undo;
  bool _allItems = false;

  void _refresh([String? toast]) => setState(() {
    _toast = toast;
    _undo = null;
  });

  Future<void> _push(Widget screen) async {
    final r = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(builder: (_) => screen));
    if (mounted) _refresh(r);
  }

  Future<void> _doUndo() async {
    final undo = _undo;
    if (undo == null) return;
    await undo();
    if (!mounted) return;
    final gone = !(await LedgerStore.instance.load()).contains(txn);
    if (!mounted) return;
    if (gone) {
      Navigator.of(context).pop();
    } else {
      _refresh('Bill taken off. The payment stays as it was.');
    }
  }

  Future<void> _askRemove() async {
    final n = txn.bill!.items.length;
    final ok = await showCoinedSheet<bool>(
      context,
      (c, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Remove the $n item${n == 1 ? '' : 's'}?',
            style: CoinedText.title,
          ),
          const SizedBox(height: 6),
          Text(
            'The items${txn.bill!.scanned ? ' and the photo' : ''} from '
            '${txn.merchant} go${txn.split != null ? ', and the split with them' : ''}. '
            'The ${formatRupees(txn.amountPaise)} payment stays, all yours in '
            '${txn.category}.',
            style: CoinedText.bodySoft,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: CoinedButton(
                  label: 'Keep',
                  primary: false,
                  onPressed: () => Navigator.of(c).pop(false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: CoinedButton(
                  label: 'Remove items',
                  danger: true,
                  onPressed: () => Navigator.of(c).pop(true),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (ok != true) return;
    await LedgerStore.instance.removeBill(txn);
    _refresh('Bill removed. The payment stays.');
  }

  void _editBill() => _push(
    BillItemsScreen(
      read: ReadBill(
        bill: txn.bill!.copy(),
        merchant: txn.merchant,
        date: txn.at,
        totalPaise: txn.amountPaise,
      ),
      txn: txn,
      editing: true,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final bill = txn.bill;
    final split = txn.split;
    final result = bill != null && split != null
        ? splitShares(bill, split, totalPaise: txn.amountPaise)
        : null;
    return CoinedPage(
      title: 'Transaction',
      nav: NavTab.transactions,
      children: [
        if (_toast != null) ...[
          CoinedToast(
            text: _toast!,
            action: _undo == null ? null : 'Undo',
            onAction: _doUndo,
          ),
          const SizedBox(height: 12),
        ],
        _summary(result),
        const SizedBox(height: 12),
        _details(),
        if (result != null) ...[const SizedBox(height: 12), _splitCard(result)],
        const SizedBox(height: 12),
        if (bill == null) ..._noBill() else ..._billCards(bill, result),
      ],
    );
  }

  Widget _summary(SplitResult? result) {
    final c = CoinedCategory.of(txn.category);
    return CoinedCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Column(
        children: [
          InitialAvatar(
            initial: txn.merchant.isEmpty ? '?' : txn.merchant[0].toUpperCase(),
            bg: c.color,
            size: 48,
          ),
          const SizedBox(height: 8),
          Text(
            txn.merchant,
            textAlign: TextAlign.center,
            style: CoinedText.subheading,
          ),
          const SizedBox(height: 2),
          Text(
            '− ${formatRupees(txn.amountPaise)}',
            style: CoinedText.title.copyWith(color: CoinedColors.roseText),
          ),
          const SizedBox(height: 6),
          if (result != null)
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Your share '),
                  TextSpan(
                    text: formatRupees(result.of(me).totalPaise),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: CoinedColors.ink,
                    ),
                  ),
                  TextSpan(text: ' counts toward ${txn.category}'),
                ],
              ),
              style: CoinedText.bodySoft,
            )
          else if (txn.bill != null)
            Text(
              'All yours · counts toward ${txn.category}',
              style: CoinedText.bodySoft,
            )
          else
            const CoinedPill('Success'),
        ],
      ),
    );
  }

  Widget _details() {
    Widget row(String a, String b, {bool top = true}) => Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: top
            ? const Border(top: BorderSide(color: CoinedColors.line))
            : null,
      ),
      child: Row(
        children: [
          Text(a, style: CoinedText.bodySoft),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              b,
              textAlign: TextAlign.right,
              style: CoinedText.body.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    return CoinedCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          row('Date', formatWhen(txn.at), top: false),
          row('Source', txn.source),
          row('Category', txn.category),
        ],
      ),
    );
  }

  Widget _splitCard(SplitResult result) {
    final split = txn.split!;
    return CoinedCard(
      color: CoinedColors.lilacTint,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 14),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Split by items',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: CoinedColors.navy,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: CoinedColors.violetText,
                ),
                onPressed: split.locked
                    ? null
                    : () => _push(SplitScreen(txn: txn)),
                child: Text(split.locked ? 'Locked' : 'Edit split'),
              ),
            ],
          ),
          for (final s in result.shares.where((s) => s.personId != me)) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Material(
                color: CoinedColors.white,
                borderRadius: BorderRadius.circular(CoinedRadius.sm),
                child: InkWell(
                  borderRadius: BorderRadius.circular(CoinedRadius.sm),
                  onTap: () => _push(PersonScreen(personId: s.personId)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        _personAvatar(s.personId, 32),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: LedgerStore.person(s.personId).name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                TextSpan(
                                  text:
                                      ' · ${s.itemCount} item${s.itemCount == 1 ? '' : 's'}',
                                ),
                              ],
                            ),
                            style: CoinedText.body,
                          ),
                        ),
                        Text(
                          split.settled.contains(s.personId)
                              ? 'paid back ✓'
                              : 'owes ${formatRupees(s.totalPaise)} ›',
                          style: CoinedText.body.copyWith(
                            fontWeight: FontWeight.w700,
                            color: split.settled.contains(s.personId)
                                ? CoinedColors.successText
                                : CoinedColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _noBill() => [
    CoinedCard(
      border: Border.all(color: CoinedColors.lilac, width: 1.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: CoinedColors.lilacTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.receipt_long_rounded,
                  color: CoinedColors.violet,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Add the bill',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: CoinedColors.navy,
                      ),
                    ),
                    Text(
                      'Keep what you bought with this payment. It\'s checked '
                      'against the ${formatRupees(txn.amountPaise)} you paid.',
                      style: CoinedText.bodySoft,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: CoinedButton(
                  label: 'Scan bill',
                  onPressed: () async {
                    await scanAndRoute(context, txn: txn);
                    if (mounted) _refresh();
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: CoinedButton(
                  label: 'Type items',
                  primary: false,
                  onPressed: () async {
                    await typeItems(context, txn: txn);
                    if (mounted) _refresh();
                  },
                ),
              ),
            ],
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: CoinedColors.inkSoft),
            onPressed: () async {
              final path = await pickBillImage();
              if (path == null || !mounted) return;
              final read = await readBill(context, path);
              if (read == null || !mounted) return;
              await _push(BillItemsScreen(read: read, txn: txn));
            },
            child: const Text('Or pick the bill from your gallery'),
          ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    CoinedCard(
      color: CoinedColors.lilacTint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Paid for others too?',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: CoinedColors.navy,
            ),
          ),
          Text(
            'Add the bill, then split it so only your share counts toward '
            '${txn.category}.',
            style: CoinedText.bodySoft,
          ),
          const SizedBox(height: 12),
          CoinedButton(
            label: 'Split this',
            onPressed: () async {
              await typeItems(context, txn: txn);
              if (mounted) _refresh();
            },
          ),
        ],
      ),
    ),
  ];

  List<Widget> _billCards(TxnBill bill, SplitResult? result) {
    final split = txn.split;
    final shown = _allItems ? bill.items : bill.items.take(6).toList();
    String who(int i) {
      if (split == null || i >= split.assign.length) return '';
      final w = split.assign[i];
      final ids = [
        for (final p in split.people)
          if ((w[p] ?? 0) > 0) p,
      ];
      if (ids.isEmpty) return 'Not assigned';
      if (ids.length == split.people.length && bill.items[i].qty <= 1) {
        return 'Everyone';
      }
      final units = ids.map((p) => w[p]!).toSet();
      final byUnits = bill.items[i].qty > 1 && units.length > 1;
      return ids
          .map((p) => LedgerStore.person(p).name + (byUnits ? ' ${w[p]}' : ''))
          .join(' + ');
    }

    final meta = [
      bill.scanned
          ? 'Scanned ${formatDay(bill.readAt)}, ${_time(bill.readAt)}'
          : 'Typed ${formatDay(bill.readAt)}',
      if (!txn.fromBill) 'added to the ${txn.source.split(' ').first} payment',
      if (bill.scanned) 'photo kept on this phone',
      if (bill.editedAt != null) 'edited ${formatDay(bill.editedAt!)}',
    ].join(' · ');
    final diff = txn.amountPaise - bill.totalPaise;
    return [
      CoinedCard(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Bill items · ${bill.items.length}',
                    style: CoinedText.subheading,
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: CoinedColors.violetText,
                  ),
                  onPressed: split?.locked == true ? null : _editBill,
                  child: const Text('Edit'),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 8),
              child: Text(meta, style: CoinedText.label),
            ),
            if (bill.imagePath != null)
              Padding(
                padding: const EdgeInsets.only(right: 8, bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => openBillImage(context, bill.imagePath!),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          File(bill.imagePath!),
                          width: 56,
                          height: 74,
                          fit: BoxFit.cover,
                          cacheWidth: 170,
                          errorBuilder: (_, _, _) => Container(
                            width: 56,
                            height: 74,
                            color: CoinedColors.lilacTint,
                            child: const Icon(Icons.broken_image_rounded),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'The bill · tap to see it whole',
                          style: CoinedText.bodySoft,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            for (var i = 0; i < shown.length; i++)
              _line(
                shown[i].name,
                shown[i].qty > 1 ? '× ${shown[i].qty}' : '',
                formatRupees(shown[i].amountPaise),
                who: who(i),
              ),
            if (bill.items.length > 6)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: CoinedColors.violetText,
                    padding: EdgeInsets.zero,
                  ),
                  onPressed: () => setState(() => _allItems = !_allItems),
                  child: Text(
                    _allItems
                        ? 'Show fewer'
                        : 'Show all ${bill.items.length} items',
                  ),
                ),
              ),
            for (final c in bill.charges)
              _line(
                c.label,
                c.included ? 'in prices' : '',
                formatRupees(c.amountPaise, decimals: c.amountPaise % 100 != 0),
                soft: true,
                who: split == null || c.included ? '' : _ruleName(c.rule),
              ),
            Container(
              padding: const EdgeInsets.fromLTRB(0, 10, 8, 10),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: CoinedColors.line)),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Total',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    formatRupees(bill.totalPaise),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            if (bill.taxIncluded)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text(
                  'GST is included in the item prices on this bill.',
                  style: CoinedText.label,
                ),
              ),
            if (diff.abs() > sumTolerancePaise)
              Padding(
                padding: const EdgeInsets.only(right: 8, bottom: 10),
                child: CoinedNotice(
                  icon: Icons.info_outline_rounded,
                  text:
                      'The bill says ${formatRupees(bill.totalPaise)}; this '
                      'payment is ${formatRupees(txn.amountPaise)}.',
                ),
              ),
          ],
        ),
      ),
      if (split == null) ...[
        const SizedBox(height: 12),
        CoinedCard(
          color: CoinedColors.lilacTint,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Shared some with friends?',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: CoinedColors.navy,
                ),
              ),
              const Text(
                'Split by items: pick what was theirs, the rest stays yours.',
                style: CoinedText.bodySoft,
              ),
              const SizedBox(height: 12),
              CoinedButton(
                label: 'Split by items',
                primary: false,
                onPressed: () => _push(SplitScreen(txn: txn)),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 4),
      Center(
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: CoinedColors.roseText,
                minimumSize: const Size(44, 44),
              ),
              onPressed: split?.locked == true ? null : _askRemove,
              child: const Text(
                'Remove bill',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
            ),
            const Text('· the payment stays', style: CoinedText.bodySoft),
          ],
        ),
      ),
    ];
  }

  Widget _line(
    String name,
    String extra,
    String amount, {
    bool soft = false,
    String who = '',
  }) => Container(
    padding: const EdgeInsets.fromLTRB(0, 9, 8, 9),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: CoinedColors.line)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: name),
                if (extra.isNotEmpty)
                  TextSpan(
                    text: ' · $extra',
                    style: const TextStyle(color: CoinedColors.inkSoft),
                  ),
              ],
            ),
            style: soft ? CoinedText.bodySoft : CoinedText.body,
          ),
        ),
        if (who.isNotEmpty) ...[
          Text(who, style: CoinedText.bodySoft),
          const SizedBox(width: 10),
        ],
        Text(
          amount,
          style: CoinedText.body.copyWith(fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

String _time(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

String _ruleName(ShareRule r) => switch (r) {
  ShareRule.proportional => 'in proportion',
  ShareRule.equal => 'equally',
  ShareRule.payer => 'only you',
};

Widget _personAvatar(String id, double size) {
  final (bg, fg) = personColors(id);
  return InitialAvatar(
    initial: LedgerStore.person(id).initial,
    bg: bg,
    fg: fg,
    size: size,
  );
}
