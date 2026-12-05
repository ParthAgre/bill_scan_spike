import 'dart:io';

import 'package:flutter/material.dart';

import 'bill_draft.dart';
import 'coined_ui.dart';
import 'ledger.dart';
import 'ledger_store.dart';
import 'review_bill_screen.dart';

/// Opens a bill photo full screen, with pinch to zoom.
void openBillImage(BuildContext context, String path) {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: const Text('Bill'),
        ),
        body: InteractiveViewer(
          maxScale: 6,
          child: Center(child: Image.file(File(path))),
        ),
      ),
    ),
  );
}

String formatWhen(DateTime d) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '${d.day} ${months[d.month - 1]} ${d.year}, '
      '$h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// coined.'s transaction detail, with the bill shown on it when one is
/// attached: the photo (tap for full screen) and the items read from it.
class TxnDetailScreen extends StatefulWidget {
  const TxnDetailScreen({super.key, required this.txn, this.banner});

  final Txn txn;

  /// A one-line confirmation shown at the top (after saving).
  final String? banner;

  @override
  State<TxnDetailScreen> createState() => _TxnDetailScreenState();
}

class _TxnDetailScreenState extends State<TxnDetailScreen> {
  Txn get txn => widget.txn;
  late String? banner = widget.banner;

  Future<void> _editBill(int index) async {
    final done = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ReviewBillScreen.edit(txn: txn, billIndex: index),
      ),
    );
    if (done != null && mounted) setState(() => banner = done);
  }

  @override
  Widget build(BuildContext context) {
    return CoinedPage(
      title: 'Transaction',
      children: [
        if (banner != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: CoinedSpace.s3,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              color: CoinedColors.gainSoft,
              borderRadius: BorderRadius.circular(CoinedRadius.md),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: CoinedColors.gain,
                ),
                const SizedBox(width: CoinedSpace.s2),
                Expanded(
                  child: Text(
                    banner!,
                    style: CoinedText.body.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: CoinedSpace.s4),
        ],
        Column(
          children: [
            CategoryAvatar(category: txn.category, size: 64),
            const SizedBox(height: CoinedSpace.s2),
            Text(txn.merchant, style: CoinedText.subheading),
            const SizedBox(height: CoinedSpace.s1),
            Text(
              formatRupees(-txn.amountPaise),
              style: CoinedText.title.copyWith(fontSize: 34, height: 1.2),
            ),
          ],
        ),
        const SizedBox(height: CoinedSpace.s5),
        CoinedCard(
          padding: const EdgeInsets.symmetric(horizontal: CoinedSpace.s4),
          child: Column(
            children: [
              _detail('Date', formatWhen(txn.at)),
              const Divider(color: CoinedColors.line, height: 1),
              _detail('Source', txn.source),
              const Divider(color: CoinedColors.line, height: 1),
              _detail('Category', txn.category),
            ],
          ),
        ),
        const SizedBox(height: CoinedSpace.s4),
        for (var i = 0; i < txn.bills.length; i++) ...[
          _BillCard(
            // A new key after each edit, so the card shows the new reading.
            key: ValueKey('${txn.bills[i].imagePath}${txn.bills[i].editedAt}'),
            bill: txn.bills[i],
            txnAmount: txn.amountPaise,
            onEdit: () => _editBill(i),
          ),
          const SizedBox(height: CoinedSpace.s3),
        ],
        if (txn.bills.isEmpty)
          const CoinedCard(
            color: CoinedColors.lilacTint,
            child: Row(
              children: [
                Icon(
                  Icons.receipt_long_rounded,
                  size: 20,
                  color: CoinedColors.inkSoft,
                ),
                SizedBox(width: CoinedSpace.s3),
                Expanded(
                  child: Text(
                    'No bill yet. Scan one and choose "Add to existing" to '
                    'keep it here.',
                    style: CoinedText.bodySoft,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _detail(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      children: [
        Text(label, style: CoinedText.bodySoft),
        const SizedBox(width: CoinedSpace.s4),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: CoinedText.body.copyWith(fontWeight: FontWeight.w500),
          ),
        ),
      ],
    ),
  );
}

class _BillCard extends StatefulWidget {
  const _BillCard({
    super.key,
    required this.bill,
    required this.txnAmount,
    required this.onEdit,
  });

  final BillAttachment bill;
  final int txnAmount;
  final VoidCallback onEdit;

  @override
  State<_BillCard> createState() => _BillCardState();
}

class _BillCardState extends State<_BillCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final b = widget.bill;
    final differs =
        b.totalPaise != null && (b.totalPaise! - widget.txnAmount).abs() > 100;
    return CoinedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: () => openBillImage(context, b.imagePath),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(CoinedRadius.sm),
                  child: Image.file(
                    File(b.imagePath),
                    width: 72,
                    height: 96,
                    fit: BoxFit.cover,
                    cacheWidth: 220,
                    errorBuilder: (_, _, _) => Container(
                      width: 72,
                      height: 96,
                      color: CoinedColors.lilacTint,
                      child: const Icon(Icons.broken_image_rounded),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: CoinedSpace.s4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Bill', style: CoinedText.subheading),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (b.items.isNotEmpty)
                          '${b.items.length} item${b.items.length == 1 ? '' : 's'}',
                        if (b.totalPaise != null)
                          'total ${formatRupees(b.totalPaise!, decimals: true)}',
                      ].join(' · '),
                      style: CoinedText.bodySoft,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      b.editedAt == null
                          ? 'Added ${formatWhen(b.addedAt)}'
                          : 'Edited ${formatWhen(b.editedAt!)}',
                      style: CoinedText.caption,
                    ),
                    const SizedBox(height: CoinedSpace.s1),
                    const Text(
                      'Tap the photo to see the whole bill.',
                      style: CoinedText.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (differs) ...[
            const SizedBox(height: CoinedSpace.s3),
            CoinedNotice(
              icon: Icons.info_outline_rounded,
              text:
                  'The bill says ${formatRupees(b.totalPaise!, decimals: true)}; '
                  'this transaction is ${formatRupees(widget.txnAmount, decimals: true)} '
                  '(a tip, a split or a part payment?).',
            ),
          ],
          const SizedBox(height: CoinedSpace.s2),
          Row(
            children: [
              if (b.items.isNotEmpty)
                InkWell(
                  onTap: () => setState(() => _open = !_open),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Text(
                          _open ? 'Hide items' : 'Show items',
                          style: CoinedText.body.copyWith(
                            color: CoinedColors.violet,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Icon(
                          _open
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          color: CoinedColors.violet,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              const Spacer(),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: CoinedColors.violet,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: widget.onEdit,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit bill'),
              ),
            ],
          ),
          if (b.items.isNotEmpty) ...[
            if (_open) ...[
              for (final i in b.items) _line(i.name, i.amountPaise),
              for (final t in b.taxes)
                _line(t.label, t.amountPaise, soft: true),
              if (b.discountPaise != 0)
                _line('Discount', -b.discountPaise, soft: true),
              if (b.roundOffPaise != 0)
                _line('Round-off', b.roundOffPaise, soft: true),
            ],
          ],
        ],
      ),
    );
  }

  Widget _line(String name, int paise, {bool soft = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            name,
            style: soft ? CoinedText.bodySoft : CoinedText.body,
          ),
        ),
        Text(
          formatRupees(paise, decimals: true),
          style: CoinedText.body.copyWith(fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

/// The mock transaction list: open a transaction to see its bill.
class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  List<Txn>? _txns;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final txns = [...await LedgerStore.instance.load()]
      ..sort((a, b) => b.at.compareTo(a.at));
    if (mounted) setState(() => _txns = txns);
  }

  Future<void> _reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Reset sample transactions?'),
        content: const Text(
          'Removes the transactions and bills added here and puts the '
          'sample transactions back.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await LedgerStore.instance.reset();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final txns = _txns;
    return CoinedPage(
      title: 'Transactions',
      subtitle: 'Sample data in this test app, not your coined. account.',
      trailing: IconButton(
        tooltip: 'Reset sample transactions',
        icon: const Icon(
          Icons.restart_alt_rounded,
          color: CoinedColors.inkSoft,
        ),
        onPressed: _reset,
      ),
      children: [
        if (txns == null) const Center(child: CircularProgressIndicator()),
        for (final t in txns ?? <Txn>[]) ...[
          CoinedCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => TxnDetailScreen(txn: t)),
              );
              _load();
            },
            child: Row(
              children: [
                CategoryAvatar(category: t.category),
                const SizedBox(width: CoinedSpace.s3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.merchant, style: CoinedText.subheading),
                      const SizedBox(height: 2),
                      Text(
                        '${t.source} · ${t.category}',
                        style: CoinedText.caption,
                      ),
                      if (t.bills.isNotEmpty) ...[
                        const SizedBox(height: CoinedSpace.s1),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: CoinedColors.lilacTint,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.receipt_long_rounded,
                                size: 12,
                                color: CoinedColors.ink,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Bill',
                                style: CoinedText.caption.copyWith(
                                  color: CoinedColors.ink,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Text(
                  formatRupees(-t.amountPaise),
                  style: CoinedText.subheading,
                ),
              ],
            ),
          ),
          const SizedBox(height: CoinedSpace.s3),
        ],
      ],
    );
  }
}
