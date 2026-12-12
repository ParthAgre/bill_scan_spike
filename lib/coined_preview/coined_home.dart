import 'package:flutter/material.dart';

import 'bill_draft.dart';
import 'bill_flow.dart';
import 'coined_ui.dart';
import 'ledger.dart';
import 'ledger_store.dart';
import 'person_screen.dart';
import 'split_math.dart';
import 'txn_screen.dart';

/// What the nav bar's scan button and tabs open. Called once at start.
void wireCoinedNav() {
  CoinedNavBar.onScan = (c) => Navigator.of(
    c,
  ).push(MaterialPageRoute(builder: (_) => const ScannerScreen()));
  CoinedNavBar.onTab = (c, tab) {
    final nav = Navigator.of(c);
    nav.popUntil((r) => r.settings.name == coinedHomeRoute || r.isFirst);
    final Widget? screen = switch (tab) {
      NavTab.home => null,
      NavTab.transactions => const TransactionsScreen(),
      NavTab.splits => const SplitsScreen(),
      NavTab.profile => const ProfileScreen(),
    };
    if (screen != null) nav.push(MaterialPageRoute(builder: (_) => screen));
  };
}

/// Opens the coined. preview at its Home.
void openCoinedPreview(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute(
      settings: const RouteSettings(name: coinedHomeRoute),
      builder: (_) => const CoinedHome(),
    ),
  );
}

/// One row of a transaction list: the Add bill chip on shop, restaurant and
/// grocery debits with no bill; bill items and your share when split.
class TxnRow extends StatelessWidget {
  const TxnRow({
    super.key,
    required this.txn,
    required this.onChanged,
    this.top = true,
  });

  final Txn txn;
  final VoidCallback onChanged;
  final bool top;

  @override
  Widget build(BuildContext context) {
    final store = LedgerStore.instance;
    final chip = store.showsAddBill(txn);
    final bill = txn.bill, split = txn.split;
    String? line;
    if (bill != null && split != null) {
      line =
          '${bill.items.length} bill items · your share '
          '${formatRupees(splitShares(bill, split, totalPaise: txn.amountPaise).of(me).totalPaise)}';
    } else if (bill != null) {
      line = '${bill.items.length} bill items · ${txn.category}';
    } else if (!chip) {
      line = '${txn.category} · ${formatDay(txn.at)}';
    }
    return InkWell(
      onTap: () async {
        await Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => TxnScreen(txn: txn)));
        onChanged();
      },
      onLongPress: chip
          ? () async {
              final no = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: Text('Stop suggesting bills for ${txn.merchant}?'),
                  content: const Text(
                    'The Add bill chip won\'t show on this merchant\'s '
                    'payments. You can still add a bill from the transaction.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Keep showing'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Stop'),
                    ),
                  ],
                ),
              );
              if (no == true) {
                await store.hideAddBill(txn.merchant);
                onChanged();
              }
            }
          : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: top
              ? const Border(top: BorderSide(color: CoinedColors.line))
              : null,
        ),
        child: Row(
          children: [
            InitialAvatar(
              initial: txn.merchant.isEmpty
                  ? '?'
                  : txn.merchant[0].toUpperCase(),
              bg: CoinedCategory.of(txn.category).color,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    txn.merchant,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CoinedText.subheading,
                  ),
                  const SizedBox(height: 3),
                  if (chip)
                    const CoinedPill(
                      'Add bill',
                      bg: CoinedColors.lilacTint,
                      fg: CoinedColors.violetText,
                      icon: Icons.receipt_long_rounded,
                    )
                  else
                    Text(line!, style: CoinedText.label),
                ],
              ),
            ),
            Text(
              '−${formatRupees(txn.amountPaise)}',
              style: CoinedText.subheading.copyWith(
                fontWeight: FontWeight.w700,
                color: CoinedColors.roseText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CoinedHome extends StatefulWidget {
  const CoinedHome({super.key});

  @override
  State<CoinedHome> createState() => _CoinedHomeState();
}

class _CoinedHomeState extends State<CoinedHome> {
  List<Txn>? _txns;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final t = [...await LedgerStore.instance.load()]
      ..sort((a, b) => b.at.compareTo(a.at));
    if (mounted) setState(() => _txns = t);
  }

  @override
  Widget build(BuildContext context) {
    final txns = _txns;
    final spent = (txns ?? [])
        .where((t) => t.at.month == 12)
        .fold(0, (s, t) => s + t.amountPaise);
    return CoinedPage(
      title: 'Hello',
      subtitle: 'coined. preview · sample data in this test app',
      back: true,
      nav: NavTab.home,
      children: [
        CoinedCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Monthly budget', style: CoinedText.bodySoft),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: formatRupees(spent)),
                    const TextSpan(
                      text: ' / ₹15,000',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: CoinedColors.inkSoft,
                      ),
                    ),
                  ],
                ),
                style: CoinedText.title,
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: (spent / 1500000).clamp(0, 1).toDouble(),
                  minHeight: 8,
                  backgroundColor: CoinedColors.lilacTint,
                  color: CoinedColors.violet,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        CoinedCard(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: Column(
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Recent activity',
                      style: CoinedText.subheading,
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: CoinedColors.violetText,
                    ),
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const TransactionsScreen(),
                        ),
                      );
                      _load();
                    },
                    child: const Text('See all ›'),
                  ),
                ],
              ),
              if (txns == null)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(),
                ),
              for (final t in (txns ?? []).take(4))
                TxnRow(txn: t, onChanged: _load),
            ],
          ),
        ),
        const SizedBox(height: 12),
        CoinedButton(
          label: '+ Add transaction',
          primary: false,
          onPressed: () async {
            await Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const AddTxnScreen()));
            _load();
          },
        ),
        const SizedBox(height: 8),
        const Text(
          'The scan button opens the scanner (switch to SCAN BILL). Long-press '
          'a row with Add bill to stop it for that merchant.',
          textAlign: TextAlign.center,
          style: CoinedText.label,
        ),
      ],
    );
  }
}

/// "Add transaction · Scan bill / Type items", then the usual form.
class AddTxnScreen extends StatefulWidget {
  const AddTxnScreen({super.key});

  @override
  State<AddTxnScreen> createState() => _AddTxnScreenState();
}

class _AddTxnScreenState extends State<AddTxnScreen> {
  int _type = 0;
  final _amount = TextEditingController();
  final _merchant = TextEditingController();
  String _category = 'Food';
  DateTime _date = DateTime.now();

  Future<void> _save() async {
    final paise = parseRupees(_amount.text);
    if (paise == null || paise <= 0 || _merchant.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add the amount and where you spent.')),
      );
      return;
    }
    final txn = await LedgerStore.instance.add(
      Txn(
        id: LedgerStore.newId(),
        merchant: _merchant.text.trim(),
        amountPaise: paise,
        at: _date,
        source: 'Cash',
        category: _category,
      ),
    );
    if (!mounted) return;
    await openTxnAfterSave(context, txn, toast: 'Transaction saved');
  }

  @override
  Widget build(BuildContext context) {
    return CoinedPage(
      title: 'Add transaction',
      children: [
        CoinedCard(
          color: CoinedColors.lilacTint,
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
                      color: CoinedColors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.document_scanner_rounded,
                      color: CoinedColors.violet,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Have the bill?',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: CoinedColors.navy,
                          ),
                        ),
                        Text(
                          'Scan it and we\'ll fill in the amount, shop, date '
                          'and items. If you already paid by UPI or card, '
                          'we\'ll find that payment.',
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
                      onPressed: () => scanAndRoute(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: CoinedButton(
                      label: 'Type items',
                      primary: false,
                      onPressed: () => typeItems(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SectionLabel('Or enter it yourself'),
        CoinedCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CoinedSegmented(
                labels: const ['Expense', 'Income'],
                selected: _type,
                onChanged: (i) => setState(() => _type = i),
              ),
              const SizedBox(height: 12),
              CoinedField(
                label: 'Amount',
                controller: _amount,
                prefix: '₹ ',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              const SizedBox(height: 12),
              CoinedField(label: 'Merchant', controller: _merchant),
              const SizedBox(height: 12),
              const Text('Category', style: CoinedText.label),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in CoinedCategory.all)
                    ChoiceChip(
                      selected: c.name == _category,
                      showCheckmark: false,
                      label: Text(c.name),
                      selectedColor: CoinedColors.violet,
                      backgroundColor: CoinedColors.lilacTint,
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.name == _category
                            ? CoinedColors.white
                            : CoinedColors.ink,
                      ),
                      onSelected: (_) => setState(() => _category = c.name),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const Text('Date', style: CoinedText.label),
              const SizedBox(height: 6),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(47),
                  side: const BorderSide(color: CoinedColors.line),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(_date.year + 1),
                  );
                  if (d != null) setState(() => _date = d);
                },
                child: Text(formatWhen(_date), style: CoinedText.subheading),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        CoinedButton(label: 'Save', onPressed: _type == 0 ? _save : null),
        if (_type == 1)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Income isn\'t part of this test app.',
              textAlign: TextAlign.center,
              style: CoinedText.label,
            ),
          ),
      ],
    );
  }
}

/// Every transaction, newest first.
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
    final t = [...await LedgerStore.instance.load()]
      ..sort((a, b) => b.at.compareTo(a.at));
    if (mounted) setState(() => _txns = t);
  }

  @override
  Widget build(BuildContext context) {
    final txns = _txns;
    return CoinedPage(
      title: 'Transactions',
      nav: NavTab.transactions,
      children: [
        if (txns == null) const Center(child: CircularProgressIndicator()),
        if (txns != null)
          CoinedCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < txns.length; i++)
                  TxnRow(txn: txns[i], onChanged: _load, top: i > 0),
              ],
            ),
          ),
      ],
    );
  }
}

/// The people you split with, and what each owes you.
class SplitsScreen extends StatefulWidget {
  const SplitsScreen({super.key});

  @override
  State<SplitsScreen> createState() => _SplitsScreenState();
}

class _SplitsScreenState extends State<SplitsScreen> {
  Map<String, int>? _owes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final owes = <String, int>{};
    for (final t in await LedgerStore.instance.load()) {
      final s = t.split, b = t.bill;
      if (s == null || b == null) continue;
      final r = splitShares(b, s, totalPaise: t.amountPaise);
      for (final sh in r.shares) {
        if (sh.personId == me || s.settled.contains(sh.personId)) continue;
        owes[sh.personId] = (owes[sh.personId] ?? 0) + sh.totalPaise;
      }
    }
    if (mounted) setState(() => _owes = owes);
  }

  @override
  Widget build(BuildContext context) {
    final owes = _owes;
    return CoinedPage(
      title: 'Splits',
      nav: NavTab.splits,
      children: [
        if (owes == null) const Center(child: CircularProgressIndicator()),
        if (owes != null && owes.isEmpty)
          const Text('Nobody owes you anything.', style: CoinedText.bodySoft),
        for (final e in (owes ?? {}).entries) ...[
          CoinedCard(
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PersonScreen(personId: e.key),
                ),
              );
              _load();
            },
            child: Row(
              children: [
                InitialAvatar(
                  initial: LedgerStore.person(e.key).initial,
                  bg: personColors(e.key).$1,
                  fg: personColors(e.key).$2,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    LedgerStore.person(e.key).name,
                    style: CoinedText.subheading,
                  ),
                ),
                Text(
                  'owes ${formatRupees(e.value)} ›',
                  style: CoinedText.body.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

/// Profile: here only the test app's reset.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return CoinedPage(
      title: 'Profile',
      nav: NavTab.profile,
      children: [
        CoinedCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Sample data', style: CoinedText.subheading),
              const SizedBox(height: 4),
              const Text(
                'Puts the sample transactions back and deletes the bills and '
                'photos added in this preview.',
                style: CoinedText.bodySoft,
              ),
              const SizedBox(height: 12),
              CoinedButton(
                label: 'Reset sample data',
                danger: true,
                onPressed: () async {
                  await LedgerStore.instance.reset();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Sample data reset.')),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
