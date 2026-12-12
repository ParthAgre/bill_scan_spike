import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'bill_draft.dart';
import 'coined_ui.dart';
import 'ledger.dart';
import 'ledger_store.dart';
import 'split_math.dart';

/// A person: what they owe you, each open split with their items, and the
/// request message (copied to share from your own apps; nothing is sent).
class PersonScreen extends StatefulWidget {
  const PersonScreen({super.key, required this.personId});
  final String personId;

  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _Open {
  _Open(this.txn, this.share);
  final Txn txn;
  final PersonShare share;
}

class _PersonScreenState extends State<PersonScreen> {
  List<_Open>? _open;
  Person get person => LedgerStore.person(widget.personId);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final txns = await LedgerStore.instance.load();
    final open = <_Open>[];
    for (final t in txns) {
      final s = t.split, b = t.bill;
      if (s == null || b == null || !s.people.contains(widget.personId)) {
        continue;
      }
      if (s.settled.contains(widget.personId)) continue;
      open.add(
        _Open(
          t,
          splitShares(b, s, totalPaise: t.amountPaise).of(widget.personId),
        ),
      );
    }
    if (mounted) setState(() => _open = open);
  }

  int get _owes => (_open ?? []).fold(0, (s, o) => s + o.share.totalPaise);

  /// "Paneer tikka sandwich", "a cold coffee", "your third of the fries".
  List<(String, String, int)> _lines(_Open o) {
    final b = o.txn.bill!, s = o.txn.split!;
    final out = <(String, String, int)>[];
    for (var i = 0; i < b.items.length && i < s.assign.length; i++) {
      final w = s.assign[i];
      final mine = w[widget.personId] ?? 0;
      if (mine == 0) continue;
      final total = w.values.fold(0, (a, u) => a + u);
      final item = b.items[i];
      final note = item.qty > 1 && w.values.any((u) => u > 1)
          ? '$mine of ${item.qty}'
          : total > 1
          ? 'shared by $total'
          : '';
      out.add((item.name, note, item.amountPaise * mine ~/ total));
    }
    return out;
  }

  String _message() {
    final o = _open!;
    final parts = [
      for (final x in o)
        '${formatRupees(x.share.totalPaise)} for ${x.txn.merchant} on '
            '${formatDay(x.txn.at)}: '
            '${_lines(x).map((l) => l.$1).join(', ')}, incl. tax & charges',
    ];
    return 'Hi ${person.name}! ${parts.join('; ')}.\nPay to: yourname@okaxis';
  }

  Future<void> _settleAll() async {
    for (final o in _open!) {
      o.txn.split!.settled.add(widget.personId);
    }
    await LedgerStore.instance.save();
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Marked as paid back. Those splits are now locked.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = _open;
    final (bg, fg) = personColors(widget.personId);
    return CoinedPage(
      title: person.name,
      nav: NavTab.splits,
      children: [
        CoinedCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          child: Row(
            children: [
              InitialAvatar(initial: person.initial, bg: bg, fg: fg, size: 56),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Owes you', style: CoinedText.bodySoft),
                  Text(formatRupees(_owes), style: CoinedText.title),
                  Text(
                    '${open?.length ?? 0} open split${open?.length == 1 ? '' : 's'}',
                    style: CoinedText.label,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: CoinedButton(
                label: 'Request',
                onPressed: open == null || open.isEmpty
                    ? null
                    : () async {
                        await Clipboard.setData(
                          ClipboardData(text: _message()),
                        );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Request copied. Paste it in WhatsApp or SMS.',
                            ),
                          ),
                        );
                      },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: CoinedButton(
                label: 'Settle all',
                primary: false,
                onPressed: open == null || open.isEmpty ? null : _settleAll,
              ),
            ),
          ],
        ),
        if (open != null && open.isNotEmpty) ...[
          const SectionLabel('Open splits'),
          for (final o in open) ...[
            CoinedCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(o.txn.merchant, style: CoinedText.subheading),
                            Text(
                              '${formatDay(o.txn.at)} · you paid '
                              '${formatRupees(o.txn.amountPaise)} · split by items',
                              style: CoinedText.label,
                            ),
                          ],
                        ),
                      ),
                      Text(
                        formatRupees(o.share.totalPaise),
                        style: CoinedText.subheading,
                      ),
                    ],
                  ),
                  const Divider(color: CoinedColors.line, height: 20),
                  for (final (name, note, paise) in _lines(o))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(text: name),
                                  if (note.isNotEmpty)
                                    TextSpan(
                                      text: ' · $note',
                                      style: const TextStyle(
                                        color: CoinedColors.inkSoft,
                                      ),
                                    ),
                                ],
                              ),
                              style: CoinedText.body,
                            ),
                          ),
                          Text(formatRupees(paise), style: CoinedText.body),
                        ],
                      ),
                    ),
                  if (o.share.chargesPaise != 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Tax & charges',
                              style: CoinedText.bodySoft,
                            ),
                          ),
                          Text(
                            formatRupees(o.share.chargesPaise),
                            style: CoinedText.body,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          const SectionLabel('Request message · sent from your phone'),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(
              color: CoinedColors.lilacTint,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
                bottomRight: Radius.circular(16),
                bottomLeft: Radius.circular(4),
              ),
            ),
            child: Text(_message(), style: CoinedText.body),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              'Shared through your own apps, as Request money does today. '
              'Nothing goes through a server.',
              style: CoinedText.label,
            ),
          ),
        ],
        if (open != null && open.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 20),
            child: Text(
              'Nothing open. All settled up.',
              textAlign: TextAlign.center,
              style: CoinedText.bodySoft,
            ),
          ),
      ],
    );
  }
}
