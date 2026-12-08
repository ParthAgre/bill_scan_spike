import 'dart:io';

import 'package:flutter/material.dart';

import 'bill_draft.dart';
import 'coined_ui.dart';
import 'ledger.dart';
import 'ledger_store.dart';
import 'txn_screen.dart';

/// "Bill items · type or check": every line of the bill editable, checked
/// against the amount paid, then saved with or without a split. Used for a
/// scanned bill, typed items, and editing a bill already saved.
class BillItemsScreen extends StatefulWidget {
  const BillItemsScreen({
    super.key,
    required this.read,
    this.txn,
    this.autoMatched = false,
    this.typed = false,
    this.editing = false,
  });

  final ReadBill read;

  /// The payment the bill is for; null saves a new transaction.
  final Txn? txn;

  /// The payment was found without asking (one clear match): say so.
  final bool autoMatched;
  final bool typed;

  /// Editing the bill on [txn]: Save changes, back to the transaction.
  final bool editing;

  @override
  State<BillItemsScreen> createState() => _BillItemsScreenState();
}

class _ItemRow {
  _ItemRow(TxnItem i)
    : name = TextEditingController(text: i.name),
      qty = TextEditingController(text: '${i.qty}'),
      amount = TextEditingController(
        text: i.amountPaise == 0 ? '' : plainRupees(i.amountPaise),
      ),
      unsure = i.unsure;
  final TextEditingController name, qty, amount;
  String? unsure;
}

class _ChargeRow {
  _ChargeRow(TxnCharge c)
    : label = TextEditingController(text: c.label),
      amount = TextEditingController(
        text: c.amountPaise == 0 ? '' : plainRupees(c.amountPaise),
      ),
      rule = c.rule,
      included = c.included,
      unsure = c.unsure;
  final TextEditingController label, amount;
  ShareRule rule;
  bool included;
  String? unsure;
}

class _BillItemsScreenState extends State<BillItemsScreen> {
  late Txn? _txn = widget.txn;
  late final _items = [for (final i in widget.read.bill.items) _ItemRow(i)];
  late final _charges = [
    for (final c in widget.read.bill.charges) _ChargeRow(c),
  ];

  // A new transaction's details.
  late final _merchant = TextEditingController(text: widget.read.merchant);
  late final _paid = TextEditingController(
    text: widget.read.totalPaise == null
        ? ''
        : plainRupees(widget.read.totalPaise!),
  );
  late DateTime? _date = widget.read.date ?? DateTime.now();
  late String _category = _guessCategory();
  late final Map<String, String> _unsure = {...widget.read.unsure};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (_items.isEmpty) _items.add(_ItemRow(TxnItem(name: '', amountPaise: 0)));
  }

  String _guessCategory() {
    if (widget.txn != null) return widget.txn!.category;
    final text = [
      widget.read.merchant,
      for (final i in widget.read.bill.items) i.name,
    ].join(' ').toLowerCase();
    bool any(List<String> w) => w.any(text.contains);
    if (any(['petrol', 'fuel', 'diesel', 'hpcl', 'bpcl'])) return 'Fuel';
    if (any(['pharma', 'medical', 'chemist', 'tablet'])) return 'Health';
    if (any(['mart', 'bazaar', 'retail', 'kirana', ' kg', 'atta', 'rice'])) {
      return 'Groceries';
    }
    if (any([
      'cafe',
      'café',
      'restaurant',
      'tea',
      'coffee',
      'ramen',
      'curry',
    ])) {
      return 'Food';
    }
    return 'Other';
  }

  /// The bill as the fields stand now (blank rows left out).
  TxnBill _bill() {
    final src = widget.read.bill;
    return TxnBill(
      imagePath: src.imagePath,
      readAt: src.readAt,
      editedAt: widget.editing ? DateTime.now() : null,
      items: [
        for (final r in _items)
          if (r.name.text.trim().isNotEmpty &&
              parseRupees(r.amount.text) != null)
            TxnItem(
              name: r.name.text.trim(),
              amountPaise: parseRupees(r.amount.text)!,
              qty: (int.tryParse(r.qty.text) ?? 1).clamp(1, 99),
            ),
      ],
      charges: [
        for (final r in _charges)
          if (parseRupees(r.amount.text) != null)
            TxnCharge(
              label: r.label.text.trim().isEmpty
                  ? 'Charge'
                  : r.label.text.trim(),
              // A discount always lowers the bill, typed with a minus or not.
              amountPaise: _isDiscount(r.label.text)
                  ? -parseRupees(r.amount.text)!.abs()
                  : parseRupees(r.amount.text)!,
              rule: r.rule,
              included: r.included,
            ),
      ],
    );
  }

  static final _discountWord = RegExp(
    r'\bdisc|\bless\b|% off\b',
    caseSensitive: false,
  );

  static bool _isDiscount(String label) =>
      _discountWord.hasMatch(label) &&
      !RegExp(r'round', caseSensitive: false).hasMatch(label);

  int? get _paidPaise =>
      _txn != null ? _txn!.amountPaise : parseRupees(_paid.text);

  int get _unsureCount =>
      _items.where((r) => r.unsure != null).length +
      _charges.where((r) => r.unsure != null).length +
      (_txn == null ? _unsure.length : 0);

  void _addCharge(String label, {ShareRule rule = ShareRule.proportional}) {
    setState(() {
      _charges.add(
        _ChargeRow(TxnCharge(label: label, amountPaise: 0, rule: rule)),
      );
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = _date ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: d,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1),
    );
    if (picked == null) return;
    setState(() {
      _date = DateTime(picked.year, picked.month, picked.day, d.hour, d.minute);
      _unsure.remove('date');
    });
  }

  /// Save, after asking about any gap between the bill and the payment.
  Future<void> _save({required bool split}) async {
    var bill = _bill();
    final paid = _paidPaise;
    if (bill.items.isEmpty) {
      _say('Add at least one item.');
      return;
    }
    if (_txn == null) {
      final missing = [
        if (_merchant.text.trim().isEmpty) 'the shop',
        if (paid == null || paid <= 0) 'the amount paid',
      ];
      if (missing.isNotEmpty) {
        _say('Add ${missing.join(' and ')} first.');
        return;
      }
    }
    final diff = paid! - bill.totalPaise;
    if (diff.abs() > sumTolerancePaise) {
      final fixed = await _askDifference(bill, paid);
      if (fixed == null) return;
      bill = fixed;
    } else if (diff != 0) {
      // Within ₹1: a round-off the bill didn't print.
      bill.charges.add(TxnCharge(label: 'Round-off', amountPaise: diff));
    }
    setState(() => _saving = true);
    await _commit(bill, split: split);
  }

  Future<void> _commit(TxnBill bill, {required bool split}) async {
    final store = LedgerStore.instance;
    var txn = _txn;
    final isNew = txn == null;
    txn ??= Txn(
      id: LedgerStore.newId(),
      merchant: _merchant.text.trim(),
      amountPaise: _paidPaise!,
      at: _date ?? DateTime.now(),
      source: widget.typed ? 'Typed' : 'Bill scan',
      category: _category,
    );
    if (bill.imagePath != null && txn.bill?.imagePath != bill.imagePath) {
      bill.imagePath = await store.keepPhoto(bill.imagePath!, txn.id);
    }
    final oldSplit = txn.split;
    txn.bill = bill;
    if (oldSplit != null) {
      // Keep who-had-what for the items still there; new items start empty.
      final a = oldSplit.assign;
      txn.split = TxnSplit(
        people: oldSplit.people,
        settled: oldSplit.settled,
        assign: [
          for (var i = 0; i < bill.items.length; i++)
            i < a.length ? a[i] : <String, int>{},
        ],
      );
    }
    if (isNew) {
      await store.add(txn);
    } else {
      await store.save();
    }
    if (!mounted) return;
    if (widget.editing) {
      Navigator.of(context).pop('Bill updated.');
      return;
    }
    final paidBy = txn.source.split(' ').first;
    final toast = isNew
        ? 'Saved as a new transaction, with the bill'
        : widget.autoMatched
        ? 'Bill added to your ${formatRupees(txn.amountPaise)} $paidBy payment'
        : 'Bill added to this payment';
    final saved = txn;
    await openTxnAfterSave(
      context,
      saved,
      toast: toast,
      undo: () async {
        if (isNew) {
          await store.delete(saved);
        } else {
          await store.removeBill(saved);
        }
      },
      thenSplit: split,
    );
  }

  /// "You paid ₹14 more": nothing pre-picked; Continue waits for a choice.
  Future<TxnBill?> _askDifference(TxnBill bill, int paid) {
    final diff = paid - bill.totalPaise;
    final more = diff > 0;
    final amt = formatRupees(diff.abs(), decimals: diff % 100 != 0);
    final options = more
        ? [
            ('tip', 'A tip I added', 'Saved as a Tip line that only you pay.'),
            (
              'share',
              'Extra charges, share them',
              'Saved as Other charges, shared in proportion like tax.',
            ),
            (
              'fix',
              'An amount on the bill is wrong',
              'Go back and correct the item or charge.',
            ),
          ]
        : [
            (
              'discount',
              'A discount at the counter',
              'Saved as a Discount line, shared in proportion.',
            ),
            (
              'fix',
              'An amount on the bill is wrong',
              'Go back and correct the item or charge.',
            ),
          ];
    String? pick;
    final via = _txn == null
        ? 'you entered ${formatRupees(paid)} as paid'
        : 'your ${_txn!.source.split(' ').first} payment was ${formatRupees(paid)}';
    return showCoinedSheet<TxnBill>(
      context,
      (c, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            more ? 'You paid $amt more' : 'You paid $amt less',
            style: CoinedText.title,
          ),
          const SizedBox(height: 4),
          Text(
            'The bill says ${formatRupees(bill.totalPaise)} and $via. '
            'What was the ${more ? 'extra' : 'difference of'} $amt?',
            style: CoinedText.bodySoft,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _box('Bill total', formatRupees(bill.totalPaise)),
              const SizedBox(width: 8),
              _box('You paid', formatRupees(paid)),
            ],
          ),
          const SizedBox(height: 16),
          for (final o in options) ...[
            CoinedOption(
              selected: pick == o.$1,
              title: o.$2,
              text: o.$3,
              onTap: () => set(() => pick = o.$1),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
          CoinedButton(
            label: 'Continue',
            onPressed: pick == null
                ? null
                : () {
                    if (pick == 'fix') {
                      Navigator.of(c).pop();
                      return;
                    }
                    bill.charges.add(
                      TxnCharge(
                        label: switch (pick) {
                          'tip' => 'Tip',
                          'share' => 'Other charges',
                          _ => 'Discount',
                        },
                        amountPaise: diff,
                        rule: pick == 'tip'
                            ? ShareRule.payer
                            : ShareRule.proportional,
                      ),
                    );
                    Navigator.of(c).pop(bill);
                  },
          ),
        ],
      ),
    );
  }

  Widget _box(String label, String value) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: CoinedColors.lilacTint,
        borderRadius: BorderRadius.circular(CoinedRadius.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: CoinedText.label),
          Text(value, style: CoinedText.subheading),
        ],
      ),
    ),
  );

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  // ------------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    final txn = _txn;
    final bill = _bill();
    final paid = _paidPaise;
    final subtitle = txn != null
        ? '${txn.merchant} · ${formatRupees(txn.amountPaise)} paid by '
              '${txn.source.split(' ').first}'
        : widget.typed
        ? 'A new transaction, typed in'
        : 'A new transaction, from the bill';
    return CoinedPage(
      title: 'Bill items',
      subtitle: subtitle,
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: widget.editing
            ? CoinedButton(
                label: 'Save changes',
                onPressed: _saving ? null : () => _save(split: false),
              )
            : Row(
                children: [
                  Expanded(
                    child: CoinedButton(
                      label: 'Save, no split',
                      primary: false,
                      onPressed: _saving ? null : () => _save(split: false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: CoinedButton(
                      label: 'Split by items',
                      onPressed: _saving ? null : () => _save(split: true),
                    ),
                  ),
                ],
              ),
      ),
      children: [
        if (widget.autoMatched && txn != null) ...[
          _matchedCard(txn),
          const SizedBox(height: 12),
        ],
        if (widget.read.bill.imagePath != null) ...[
          _photoRow(widget.read.bill.imagePath!),
          const SizedBox(height: 12),
        ],
        if (_unsureCount > 0) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: CoinedColors.warningSoft,
              borderRadius: BorderRadius.circular(CoinedRadius.sm),
            ),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text:
                        '$_unsureCount field${_unsureCount == 1 ? '' : 's'} to check. ',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const TextSpan(
                    text: 'The phone wasn\'t sure about the highlighted ones.',
                  ),
                ],
              ),
              style: CoinedText.body,
            ),
          ),
          const SizedBox(height: 4),
        ],
        if (txn == null) ...[const SectionLabel('Details'), _detailsCard()],
        _columnsHeader(),
        for (var i = 0; i < _items.length; i++) _itemRow(i),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(
              foregroundColor: CoinedColors.violetText,
              minimumSize: const Size(44, 44),
            ),
            onPressed: () => setState(
              () => _items.add(_ItemRow(TxnItem(name: '', amountPaise: 0))),
            ),
            child: const Text(
              '+ Add item',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        const SectionLabel('Tax & charges'),
        for (var i = 0; i < _charges.length; i++) _chargeRow(i),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, rule) in [
              ('Discount', ShareRule.proportional),
              ('Packaging', ShareRule.equal),
              ('Delivery', ShareRule.equal),
              ('Tip', ShareRule.payer),
              ('Round-off', ShareRule.proportional),
            ])
              ActionChip(
                label: Text('+ $label'),
                labelStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: CoinedColors.ink,
                ),
                backgroundColor: CoinedColors.white,
                side: const BorderSide(color: CoinedColors.lilac, width: 1.5),
                shape: const StadiumBorder(),
                onPressed: () => _addCharge(label, rule: rule),
              ),
          ],
        ),
        const SizedBox(height: 20),
        _totals(bill, paid),
        const SizedBox(height: 10),
        const Text(
          'Items stay on the transaction either way. The photo stays on your '
          'phone with it, never uploaded.',
          textAlign: TextAlign.center,
          style: CoinedText.label,
        ),
      ],
    );
  }

  Widget _matchedCard(Txn txn) => CoinedCard(
    color: CoinedColors.successSoft,
    child: Row(
      children: [
        const Icon(Icons.link_rounded, color: CoinedColors.successText),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Found your payment: ${txn.merchant}, '
            '${formatRupees(txn.amountPaise)} on ${formatDay(txn.at)}. '
            'The bill will be added to it.',
            style: CoinedText.body.copyWith(color: CoinedColors.successText),
          ),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: CoinedColors.violetText,
            minimumSize: const Size(44, 44),
          ),
          onPressed: () => setState(() => _txn = null),
          child: const Text('Not this'),
        ),
      ],
    ),
  );

  Widget _photoRow(String path) => CoinedCard(
    padding: const EdgeInsets.all(10),
    onTap: () => openBillImage(context, path),
    child: Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.file(
            File(path),
            width: 44,
            height: 58,
            fit: BoxFit.cover,
            cacheWidth: 140,
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Text(
            'Tap to compare with the photo',
            style: CoinedText.bodySoft,
          ),
        ),
        const Icon(Icons.zoom_in_rounded, color: CoinedColors.inkSoft),
      ],
    ),
  );

  Widget _detailsCard() {
    return CoinedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CoinedField(
            label: 'Shop',
            controller: _merchant,
            unsure: _unsure['merchant'],
            onChanged: (_) => setState(() => _unsure.remove('merchant')),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CoinedField(
                  label: 'Amount paid',
                  controller: _paid,
                  prefix: '₹ ',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  unsure: _unsure['total'],
                  onChanged: (_) => setState(() => _unsure.remove('total')),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Date', style: CoinedText.label),
                    const SizedBox(height: 6),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(47),
                        backgroundColor: _unsure['date'] != null
                            ? CoinedColors.warnFill
                            : CoinedColors.white,
                        side: BorderSide(
                          color: _unsure['date'] != null
                              ? CoinedColors.warnBorder
                              : CoinedColors.line,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _pickDate,
                      child: Text(
                        _date == null
                            ? 'Pick a date'
                            : '${formatDay(_date!)} ${_date!.year}',
                        style: CoinedText.subheading,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text('Category', style: CoinedText.label),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in CoinedCategory.all)
                ChoiceChip(
                  selected: c.name == _category,
                  showCheckmark: false,
                  avatar: Icon(
                    c.icon,
                    size: 16,
                    color: c.name == _category
                        ? CoinedColors.white
                        : CoinedColors.inkSoft,
                  ),
                  label: Text(c.name),
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: c.name == _category
                        ? CoinedColors.white
                        : CoinedColors.ink,
                  ),
                  selectedColor: CoinedColors.violet,
                  backgroundColor: CoinedColors.lilacTint,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  onSelected: (_) => setState(() => _category = c.name),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _columnsHeader() => const Padding(
    padding: EdgeInsets.fromLTRB(4, 20, 36, 8),
    child: Row(
      children: [
        Expanded(child: Text('ITEM', style: CoinedText.label)),
        SizedBox(
          width: 44,
          child: Text(
            'QTY',
            textAlign: TextAlign.center,
            style: CoinedText.label,
          ),
        ),
        SizedBox(width: 8),
        SizedBox(
          width: 84,
          child: Text(
            'AMOUNT',
            textAlign: TextAlign.right,
            style: CoinedText.label,
          ),
        ),
      ],
    ),
  );

  InputDecoration _in({bool unsure = false, String? hint}) => InputDecoration(
    isDense: true,
    hintText: hint,
    filled: true,
    fillColor: unsure ? CoinedColors.warningSoft : CoinedColors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(
        color: unsure ? CoinedColors.warnBorder : CoinedColors.line,
        width: unsure ? 1.5 : 1,
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: CoinedColors.violet, width: 1.5),
    ),
  );

  Widget _removeButton(VoidCallback onTap) => SizedBox(
    width: 36,
    child: IconButton(
      tooltip: 'Remove',
      visualDensity: VisualDensity.compact,
      icon: const Icon(
        Icons.close_rounded,
        size: 18,
        color: CoinedColors.inkSoft,
      ),
      onPressed: onTap,
    ),
  );

  Widget _itemRow(int i) {
    final r = _items[i];
    final u = r.unsure != null;
    void edited(String _) => setState(() => r.unsure = null);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: r.name,
                  style: CoinedText.body,
                  decoration: _in(unsure: u, hint: 'Item'),
                  onChanged: edited,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 44,
                child: TextField(
                  controller: r.qty,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  style: CoinedText.body,
                  decoration: _in(),
                  onChanged: edited,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 84,
                child: TextField(
                  controller: r.amount,
                  textAlign: TextAlign.right,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: CoinedText.body.copyWith(fontWeight: FontWeight.w600),
                  decoration: _in(unsure: u, hint: '₹0'),
                  onChanged: edited,
                ),
              ),
              _removeButton(() => setState(() => _items.removeAt(i))),
            ],
          ),
          if (u)
            Padding(
              padding: const EdgeInsets.only(top: 2, left: 4),
              child: Text(
                r.unsure!,
                style: CoinedText.caption.copyWith(
                  color: CoinedColors.warningText,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _chargeRow(int i) {
    final r = _charges[i];
    final u = r.unsure != null;
    void edited(String _) => setState(() => r.unsure = null);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: r.label,
                  style: CoinedText.body,
                  decoration: _in(unsure: u, hint: 'Charge'),
                  onChanged: edited,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 84,
                child: TextField(
                  controller: r.amount,
                  textAlign: TextAlign.right,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  style: CoinedText.body.copyWith(fontWeight: FontWeight.w600),
                  decoration: _in(unsure: u, hint: '₹0'),
                  onChanged: edited,
                ),
              ),
              _removeButton(() => setState(() => _charges.removeAt(i))),
            ],
          ),
          if (u)
            Padding(
              padding: const EdgeInsets.only(top: 2, left: 4),
              child: Text(
                r.unsure!,
                style: CoinedText.caption.copyWith(
                  color: CoinedColors.warningText,
                ),
              ),
            ),
          if (r.included || _looksLikeTax(r))
            Padding(
              padding: const EdgeInsets.only(left: 4, top: 2),
              child: InkWell(
                onTap: () => setState(() => r.included = !r.included),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        r.included
                            ? Icons.check_box_rounded
                            : Icons.check_box_outline_blank_rounded,
                        size: 18,
                        color: CoinedColors.violet,
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        'Already in the item prices',
                        style: CoinedText.bodySoft,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  bool _looksLikeTax(_ChargeRow r) =>
      RegExp(r'gst|vat|cess', caseSensitive: false).hasMatch(r.label.text);

  Widget _totals(TxnBill bill, int? paid) {
    final diff = paid == null ? null : paid - bill.totalPaise;
    final ok = diff != null && diff.abs() <= sumTolerancePaise;
    Widget line(String a, String b, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              a,
              style: bold ? CoinedText.subheading : CoinedText.bodySoft,
            ),
          ),
          Text(
            b,
            style: bold
                ? CoinedText.subheading.copyWith(fontWeight: FontWeight.w700)
                : CoinedText.body,
          ),
        ],
      ),
    );
    final inPrices = bill.charges
        .where((c) => c.included)
        .fold(0, (s, c) => s + c.amountPaise);
    return CoinedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line('Items', formatRupees(bill.itemsPaise, decimals: true)),
          line(
            'Tax & charges',
            formatRupees(bill.chargesPaise, decimals: true),
          ),
          if (inPrices != 0)
            line(
              'GST in the item prices',
              formatRupees(inPrices, decimals: true),
            ),
          const Divider(color: CoinedColors.line, height: 16),
          line(
            'Bill total',
            formatRupees(bill.totalPaise, decimals: true),
            bold: true,
          ),
          if (diff != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: ok ? CoinedColors.successSoft : CoinedColors.warningSoft,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    ok ? Icons.check_circle_rounded : Icons.info_rounded,
                    size: 16,
                    color: ok
                        ? CoinedColors.successText
                        : CoinedColors.warningText,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      ok
                          ? 'Matches the ${formatRupees(paid!)} you paid'
                          : '${formatRupees(diff.abs(), decimals: diff % 100 != 0)} '
                                '${diff > 0 ? 'less' : 'more'} than the '
                                '${formatRupees(paid!)} you paid',
                      style: CoinedText.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: ok
                            ? CoinedColors.successText
                            : CoinedColors.warningText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Opens the bill photo full screen, with pinch to zoom.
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
