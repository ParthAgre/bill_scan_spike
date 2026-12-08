import 'package:flutter/material.dart';

import 'bill_draft.dart';
import 'bill_items_screen.dart';
import 'coined_ui.dart';
import 'ledger.dart';

/// "Bill read · Which payment is this bill for?": only when more than one
/// payment could fit (one clear match is added without asking).
class MatchScreen extends StatefulWidget {
  const MatchScreen({super.key, required this.read, required this.matches});

  final ReadBill read;
  final List<TxnMatch> matches;

  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  /// A payment's id, or '' for "None of these". Starts on the best match.
  late String? _pick = widget.matches.first.clear
      ? widget.matches.first.txn.id
      : null;

  String _when(DateTime at) {
    final bill = widget.read.date ?? DateTime.now();
    final days = DateTime(
      at.year,
      at.month,
      at.day,
    ).difference(DateTime(bill.year, bill.month, bill.day)).inDays;
    final h = at.hour % 12 == 0 ? 12 : at.hour % 12;
    final time =
        '$h:${at.minute.toString().padLeft(2, '0')} ${at.hour < 12 ? 'AM' : 'PM'}';
    final day = switch (days) {
      0 => 'Same day',
      -1 => 'Day before',
      1 => 'Day after',
      _ => formatDay(at),
    };
    return '$day, $time';
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.read;
    final head = [
      if (r.merchant.isNotEmpty) r.merchant,
      if (r.date != null) formatDay(r.date!),
      '${r.bill.items.length} item${r.bill.items.length == 1 ? '' : 's'}',
      if (r.totalPaise != null) formatRupees(r.totalPaise!),
    ].join(' · ');
    final next = _pick == null
        ? 'Choose a payment'
        : _pick == ''
        ? 'Check items · save as new'
        : 'Check items · add to this payment';
    return CoinedPage(
      title: 'Bill read',
      subtitle: head,
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CoinedButton(
              label: next,
              onPressed: _pick == null
                  ? null
                  : () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute(
                        builder: (_) => BillItemsScreen(
                          read: r,
                          txn: _pick == ''
                              ? null
                              : widget.matches
                                    .firstWhere((m) => m.txn.id == _pick)
                                    .txn,
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 10),
            const Text(
              'You can check every item before it\'s saved. The photo stays '
              'on your phone.',
              textAlign: TextAlign.center,
              style: CoinedText.label,
            ),
          ],
        ),
      ),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 0, 4, 4),
          child: Text(
            'Which payment is this bill for?',
            style: CoinedText.subheading,
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(
            'Adding it to a payment you already have keeps it from being '
            'counted twice.',
            style: CoinedText.bodySoft,
          ),
        ),
        for (final m in widget.matches) ...[
          CoinedOption(
            selected: _pick == m.txn.id,
            title: m.txn.merchant,
            trailing: formatRupees(m.txn.amountPaise),
            text: '${_when(m.txn.at)} · ${m.txn.source}',
            extra: m.clear
                ? Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: CoinedPill(
                        m.sameShop
                            ? 'Same amount and shop'
                            : 'Same amount, near that time',
                      ),
                    ),
                  )
                : null,
            onTap: () => setState(() => _pick = m.txn.id),
          ),
          const SizedBox(height: 8),
        ],
        CoinedOption(
          selected: _pick == '',
          title: 'None of these',
          text: 'Save as a new transaction (cash, or a card we don\'t track)',
          onTap: () => setState(() => _pick = ''),
        ),
      ],
    );
  }
}
