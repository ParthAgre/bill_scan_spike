import 'dart:io';

import 'package:flutter/material.dart';

import '../parser/bill_parser.dart';
import 'bill_draft.dart';
import 'coined_ui.dart';
import 'ledger.dart';
import 'ledger_store.dart';
import 'txn_detail_screen.dart';

/// What coined. would show after a bill is scanned: the parser's reading,
/// every field editable, a sum check that follows the edits, then either a
/// new transaction or the bill attached to one coined. already has.
///
/// [ReviewBillScreen.edit] opens a bill already on a transaction again: the
/// same fields and sum check, saved back onto that transaction.
class ReviewBillScreen extends StatefulWidget {
  const ReviewBillScreen({
    super.key,
    required ParsedBill this.bill,
    required this.imagePath,
  }) : txn = null,
       billIndex = 0;

  ReviewBillScreen.edit({
    super.key,
    required Txn this.txn,
    required this.billIndex,
  }) : bill = null,
       imagePath = txn.bills[billIndex].imagePath;

  /// The parser's reading (a new scan); null when editing.
  final ParsedBill? bill;
  final String imagePath;

  /// When editing: the transaction and which of its bills.
  final Txn? txn;
  final int billIndex;

  @override
  State<ReviewBillScreen> createState() => _ReviewBillScreenState();
}

class _Row {
  _Row(String name, int paise)
    : name = TextEditingController(text: name),
      amount = TextEditingController(text: _plain(paise));
  final TextEditingController name;
  final TextEditingController amount;
}

String _plain(int paise) {
  final r = paise ~/ 100;
  final p = (paise.abs() % 100).toString().padLeft(2, '0');
  return paise < 0 && r == 0 ? '-0.$p' : '$r.$p';
}

class _ReviewBillScreenState extends State<ReviewBillScreen> {
  bool get _editing => widget.txn != null;

  /// Editing a bill on a transaction that came from a bill scan: the
  /// transaction's details are the bill's, so they can be edited too. A UPI
  /// or SMS transaction keeps its own merchant, amount and date.
  bool get _ownsTxn => widget.txn?.source == 'Bill scan';

  late final BillDraft _draft = _editing
      ? BillDraft.fromAttachment(
          widget.txn!.bills[widget.billIndex],
          widget.txn!,
        )
      : BillDraft.fromParsed(widget.bill!);
  late final _merchant = TextEditingController(text: _draft.merchant);
  late final _total = TextEditingController(
    text: _draft.totalPaise == null ? '' : _plain(_draft.totalPaise!),
  );
  late final _items = [
    for (final i in _draft.items) _Row(i.name, i.amountPaise),
  ];
  late final _taxes = [
    for (final t in _draft.taxes) _Row(t.label, t.amountPaise),
  ];
  late final _discount = TextEditingController(
    text: _draft.discountPaise == 0 ? '' : _plain(_draft.discountPaise),
  );
  late final _roundOff = TextEditingController(
    text: _draft.roundOffPaise == 0 ? '' : _plain(_draft.roundOffPaise),
  );

  late String _category = widget.txn?.category ?? _guessCategory();
  int _mode = 0; // 0 new transaction, 1 add to existing
  List<TxnMatch>? _matches;
  String? _chosenId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (!_editing) _loadMatches();
  }

  Future<void> _loadMatches() async {
    final txns = await LedgerStore.instance.load();
    if (!mounted) return;
    setState(() {
      _matches = rankMatches(
        txns,
        amountPaise: _draft.totalPaise,
        date: _draft.date,
      );
      final likely = _matches!.where((m) => m.likely).toList();
      if (likely.isNotEmpty) {
        _mode = 1;
        _chosenId = likely.first.txn.id;
      }
    });
  }

  String _guessCategory() {
    final text = [
      _draft.merchant,
      for (final i in _draft.items) i.name,
    ].join(' ').toLowerCase();
    bool any(List<String> words) => words.any(text.contains);
    if (any(['petrol', 'fuel', 'diesel', 'hpcl', 'bpcl', 'indian oil'])) {
      return 'Fuel';
    }
    if (any(['pharma', 'medical', 'chemist', 'tablet', 'syrup'])) {
      return 'Health';
    }
    if (any(['mart', 'bazaar', 'retail', 'supermarket', 'kirana', ' kg'])) {
      return 'Groceries';
    }
    if (any([
      'cafe',
      'restaurant',
      'tea',
      'coffee',
      'ramen',
      'curry',
      'soda',
      'brownie',
      'dine',
    ])) {
      return 'Food';
    }
    return 'Other';
  }

  /// Copies the text fields into the draft and redraws (sum check, matches).
  void _sync() {
    _draft
      ..merchant = _merchant.text
      ..totalPaise = parseRupees(_total.text)
      ..discountPaise = (parseRupees(_discount.text) ?? 0).abs()
      ..roundOffPaise = parseRupees(_roundOff.text) ?? 0;
    _draft.items
      ..clear()
      ..addAll([
        for (final r in _items)
          if (parseRupees(r.amount.text) != null)
            DraftItem(
              name: r.name.text,
              amountPaise: parseRupees(r.amount.text)!,
            ),
      ]);
    _draft.taxes
      ..clear()
      ..addAll([
        for (final r in _taxes)
          if (parseRupees(r.amount.text) != null)
            DraftTax(
              label: r.name.text,
              amountPaise: parseRupees(r.amount.text)!,
            ),
      ]);
    setState(() {});
  }

  void _edited(String key) {
    _draft.unsure.remove(key);
    _sync();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = _draft.date ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: d,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1),
    );
    if (picked == null) return;
    setState(() {
      _draft.date = DateTime(
        picked.year,
        picked.month,
        picked.day,
        d.hour,
        d.minute,
      );
      _draft.unsure.remove('date');
    });
    _refreshMatches();
  }

  Future<void> _refreshMatches() async {
    if (_editing) return;
    final txns = await LedgerStore.instance.load();
    setState(() {
      _matches = rankMatches(
        txns,
        amountPaise: _draft.totalPaise,
        date: _draft.date,
      );
    });
  }

  BillAttachment Function(String) get _attachment =>
      (path) => _billFrom(path, DateTime.now());

  BillAttachment _billFrom(String path, DateTime addedAt, {DateTime? edited}) =>
      BillAttachment(
        imagePath: path,
        addedAt: addedAt,
        editedAt: edited,
        items: [
          for (final i in _draft.items)
            (name: i.name, amountPaise: i.amountPaise),
        ],
        taxes: [
          for (final t in _draft.taxes)
            (label: t.label, amountPaise: t.amountPaise),
        ],
        totalPaise: _draft.totalPaise,
        discountPaise: _draft.discountPaise,
        roundOffPaise: _draft.roundOffPaise,
      );

  Future<void> _saveEdit() async {
    _sync();
    setState(() => _saving = true);
    final txn = widget.txn!;
    final old = txn.bills[widget.billIndex];
    if (_ownsTxn) {
      txn
        ..merchant = _draft.merchant.trim()
        ..amountPaise = _draft.totalPaise!
        ..at = _draft.date!
        ..category = _category;
    }
    await LedgerStore.instance.updateBill(
      txn,
      widget.billIndex,
      _billFrom(old.imagePath, old.addedAt, edited: DateTime.now()),
    );
    if (mounted) Navigator.of(context).pop('Bill updated.');
  }

  Future<void> _removeBill() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove this bill?'),
        content: Text(
          _ownsTxn
              ? 'The photo and the items are deleted. The transaction stays.'
              : 'The photo and the items are deleted from this transaction. '
                    'The transaction itself stays as it is.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep bill'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove bill'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await LedgerStore.instance.removeBill(widget.txn!, widget.billIndex);
    if (mounted) Navigator.of(context).pop('Bill removed.');
  }

  Future<void> _save() async {
    _sync();
    setState(() => _saving = true);
    final store = LedgerStore.instance;
    Txn txn;
    if (_mode == 0) {
      txn = await store.add(
        Txn(
          id: LedgerStore.newId(),
          merchant: _draft.merchant.trim(),
          amountPaise: _draft.totalPaise!,
          at: _draft.date!,
          source: 'Bill scan',
          category: _category,
        ),
      );
    } else {
      txn = (await store.load()).firstWhere((t) => t.id == _chosenId);
    }
    await store.attach(txn, widget.imagePath, _attachment);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => TxnDetailScreen(
          txn: txn,
          banner: _mode == 0
              ? 'Saved as a new transaction, with the bill.'
              : 'Bill added to this transaction.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final check = _draft.check;
    final missing = _draft.missing;
    if (_editing) return _editBuild(check, missing);
    final canSave =
        !_saving && (_mode == 0 ? missing.isEmpty : _chosenId != null);
    return CoinedPage(
      title: 'Scanned bill',
      subtitle: 'Check the details, then save it.',
      bottom: CoinedButton(
        label: _mode == 0 ? 'Save transaction' : 'Add bill',
        onPressed: canSave ? _save : null,
      ),
      children: [
        _billHeader(check),
        const SizedBox(height: CoinedSpace.s6),
        _sectionTitle('Details'),
        _detailsCard(),
        const SizedBox(height: CoinedSpace.s6),
        _sectionTitle('On the bill'),
        _itemsCard(),
        const SizedBox(height: CoinedSpace.s3),
        _checkPanel(check),
        const SizedBox(height: CoinedSpace.s6),
        _sectionTitle('Save to'),
        CoinedSegmented(
          labels: const ['New transaction', 'Add to existing'],
          selected: _mode,
          onChanged: (i) => setState(() => _mode = i),
        ),
        const SizedBox(height: CoinedSpace.s3),
        if (_mode == 0) _newTxnNote(missing) else ..._matchList(),
      ],
    );
  }

  Widget _editBuild(DraftCheck check, List<String> missing) {
    final canSave = !_saving && (!_ownsTxn || missing.isEmpty);
    return CoinedPage(
      title: 'Edit bill',
      subtitle: _ownsTxn
          ? 'Fix what was read. The transaction changes with it.'
          : 'Fix what was read. The ${widget.txn!.source.split(' ').first} '
                'payment itself stays as it is.',
      bottom: CoinedButton(
        label: 'Save changes',
        onPressed: canSave ? _saveEdit : null,
      ),
      children: [
        _billHeader(check),
        const SizedBox(height: CoinedSpace.s6),
        _sectionTitle('Details'),
        if (_ownsTxn)
          _detailsCard()
        else
          CoinedCard(
            child: CoinedField(
              label: 'Total on the bill',
              controller: _total,
              prefix: '₹ ',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => _edited('total'),
            ),
          ),
        if (_ownsTxn && missing.isNotEmpty) ...[
          const SizedBox(height: CoinedSpace.s2),
          CoinedNotice(
            icon: Icons.info_outline_rounded,
            text: 'Add the ${missing.join(' and ')} to save.',
          ),
        ],
        const SizedBox(height: CoinedSpace.s6),
        _sectionTitle('On the bill'),
        _itemsCard(),
        const SizedBox(height: CoinedSpace.s3),
        _checkPanel(check),
        const SizedBox(height: CoinedSpace.s4),
        Center(
          child: TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: CoinedColors.inkSoft),
            onPressed: _saving ? null : _removeBill,
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('Remove bill from this transaction'),
          ),
        ),
      ],
    );
  }

  Widget _detailsCard() {
    return CoinedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CoinedField(
            label: 'Merchant',
            controller: _merchant,
            unsure: _draft.unsure['merchant'],
            onChanged: (_) => _edited('merchant'),
          ),
          const SizedBox(height: CoinedSpace.s3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CoinedField(
                  label: 'Amount paid',
                  controller: _total,
                  prefix: '₹ ',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  unsure: _draft.unsure['total'],
                  onChanged: (_) {
                    _edited('total');
                    _refreshMatches();
                  },
                ),
              ),
              const SizedBox(width: CoinedSpace.s3),
              Expanded(child: _dateField()),
            ],
          ),
          const SizedBox(height: CoinedSpace.s4),
          const Text('Category', style: CoinedText.label),
          const SizedBox(height: CoinedSpace.s2),
          Wrap(
            spacing: CoinedSpace.s2,
            runSpacing: CoinedSpace.s2,
            children: [for (final c in CoinedCategory.all) _categoryChip(c)],
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: CoinedSpace.s2),
    child: Text(text, style: CoinedText.subheading),
  );

  Widget _billHeader(DraftCheck check) {
    return CoinedCard(
      child: Row(
        children: [
          GestureDetector(
            onTap: () => openBillImage(context, widget.imagePath),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(CoinedRadius.sm),
              child: Image.file(
                File(widget.imagePath),
                width: 64,
                height: 84,
                fit: BoxFit.cover,
                cacheWidth: 200,
              ),
            ),
          ),
          const SizedBox(width: CoinedSpace.s4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _draft.merchant.isEmpty
                      ? 'Merchant not read'
                      : _draft.merchant,
                  style: CoinedText.subheading,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  _draft.totalPaise == null
                      ? '₹ —'
                      : formatRupees(_draft.totalPaise!, decimals: true),
                  style: CoinedText.title,
                ),
                const SizedBox(height: CoinedSpace.s1),
                Text(
                  _editing
                      ? 'Tap the photo to compare.'
                      : _draft.unsure.isEmpty && check.passed
                      ? 'Read and adds up. Tap the photo to compare.'
                      : 'Fields in yellow need a look. Tap the photo to compare.',
                  style: CoinedText.caption,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _dateField() {
    final d = _draft.date;
    final unsure = _draft.unsure['date'];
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Date', style: CoinedText.label),
        const SizedBox(height: CoinedSpace.s1 + 2),
        InkWell(
          borderRadius: BorderRadius.circular(CoinedRadius.sm),
          onTap: _pickDate,
          child: Container(
            height: 47,
            padding: const EdgeInsets.symmetric(horizontal: CoinedSpace.s4),
            decoration: BoxDecoration(
              color: unsure != null
                  ? CoinedColors.warnFill
                  : CoinedColors.white,
              borderRadius: BorderRadius.circular(CoinedRadius.sm),
              border: Border.all(
                color: unsure != null
                    ? CoinedColors.warnBorder
                    : CoinedColors.line,
                width: unsure != null ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    d == null
                        ? 'Pick a date'
                        : '${d.day} ${months[d.month - 1]} ${d.year}',
                    style: CoinedText.subheading,
                  ),
                ),
                const Icon(
                  Icons.calendar_today_rounded,
                  size: 16,
                  color: CoinedColors.inkSoft,
                ),
              ],
            ),
          ),
        ),
        if (unsure != null) ...[
          const SizedBox(height: CoinedSpace.s1),
          Text(
            unsure,
            style: CoinedText.caption.copyWith(color: CoinedColors.warnText),
          ),
        ],
      ],
    );
  }

  Widget _categoryChip(CoinedCategory c) {
    final on = c.name == _category;
    return GestureDetector(
      onTap: () => setState(() => _category = c.name),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: on ? CoinedColors.violet : CoinedColors.lilacTint,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              c.icon,
              size: 15,
              color: on ? CoinedColors.white : CoinedColors.inkSoft,
            ),
            const SizedBox(width: 6),
            Text(
              c.name,
              style: CoinedText.label.copyWith(
                color: on ? CoinedColors.white : CoinedColors.ink,
                fontWeight: on ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _itemsCard() {
    final parserItems = widget.bill?.items ?? const [];
    return CoinedCard(
      padding: const EdgeInsets.fromLTRB(
        CoinedSpace.s4,
        CoinedSpace.s3,
        CoinedSpace.s2,
        CoinedSpace.s2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: CoinedSpace.s2),
              child: Text(
                'No items read. Add them, or save the total only.',
                style: CoinedText.bodySoft,
              ),
            ),
          for (var i = 0; i < _items.length; i++)
            _lineRow(
              _items[i],
              unsure: i < parserItems.length && !parserItems[i].sure
                  ? parserItems[i].reasons.first
                  : null,
              onRemove: () {
                _items.removeAt(i);
                _sync();
              },
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: CoinedColors.violet),
              onPressed: () {
                _items.add(_Row('', 0)..amount.clear());
                _sync();
              },
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add item'),
            ),
          ),
          if (_taxes.isNotEmpty) ...[
            const Divider(color: CoinedColors.line, height: 8),
            for (var i = 0; i < _taxes.length; i++)
              _lineRow(
                _taxes[i],
                onRemove: () {
                  _taxes.removeAt(i);
                  _sync();
                },
              ),
          ],
          if (_discount.text.isNotEmpty || _roundOff.text.isNotEmpty)
            const Divider(color: CoinedColors.line, height: 8),
          if (_discount.text.isNotEmpty) _fixedRow('Discount', _discount),
          if (_roundOff.text.isNotEmpty)
            _fixedRow(
              'Round-off',
              _roundOff,
              unsure: _draft.unsure['roundOff'],
            ),
        ],
      ),
    );
  }

  InputDecoration _inline({String? hint, bool unsure = false}) =>
      InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: CoinedText.bodySoft,
        filled: unsure,
        fillColor: CoinedColors.warnFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(
            color: unsure ? CoinedColors.warnBorder : Colors.transparent,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: CoinedColors.violet),
        ),
      );

  Widget _lineRow(_Row r, {String? unsure, required VoidCallback onRemove}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: r.name,
              style: CoinedText.body,
              decoration: _inline(hint: 'Item', unsure: unsure != null),
              onChanged: (_) => _sync(),
            ),
          ),
          SizedBox(
            width: 104,
            child: TextField(
              controller: r.amount,
              textAlign: TextAlign.right,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              style: CoinedText.body.copyWith(fontWeight: FontWeight.w600),
              decoration: _inline(hint: '0.00', unsure: unsure != null),
              onChanged: (_) => _sync(),
            ),
          ),
          IconButton(
            tooltip: 'Remove',
            visualDensity: VisualDensity.compact,
            icon: const Icon(
              Icons.close_rounded,
              size: 18,
              color: CoinedColors.inkSoft,
            ),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }

  Widget _fixedRow(String label, TextEditingController c, {String? unsure}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(label, style: CoinedText.bodySoft),
            ),
          ),
          SizedBox(
            width: 104,
            child: TextField(
              controller: c,
              textAlign: TextAlign.right,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              style: CoinedText.body.copyWith(fontWeight: FontWeight.w600),
              decoration: _inline(unsure: unsure != null),
              onChanged: (_) {
                if (identical(c, _roundOff)) _draft.unsure.remove('roundOff');
                _sync();
              },
            ),
          ),
          const SizedBox(width: 48),
        ],
      ),
    );
  }

  Widget _checkPanel(DraftCheck check) {
    if (!check.ran) {
      return const CoinedNotice(
        icon: Icons.info_outline_rounded,
        text:
            'Add the items and the amount paid to check that the bill adds up.',
      );
    }
    final parts = [
      'Items ${formatRupees(check.itemsPaise, decimals: true)}',
      if (check.taxPaise != 0 && !check.taxIncluded)
        '+ tax ${formatRupees(check.taxPaise, decimals: true)}',
      if (check.discountPaise != 0)
        '− discount ${formatRupees(check.discountPaise, decimals: true)}',
      if (check.roundOffPaise != 0)
        '${check.roundOffPaise < 0 ? '−' : '+'} round-off '
            '${formatRupees(check.roundOffPaise.abs(), decimals: true)}',
    ].join(' ');
    if (check.passed) {
      return Container(
        padding: const EdgeInsets.symmetric(
          horizontal: CoinedSpace.s3,
          vertical: 10,
        ),
        decoration: BoxDecoration(
          color: CoinedColors.gainSoft,
          borderRadius: BorderRadius.circular(CoinedRadius.md),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.check_circle_rounded,
              size: 18,
              color: CoinedColors.gain,
            ),
            const SizedBox(width: CoinedSpace.s2),
            Expanded(
              child: Text(
                'Adds up. $parts = '
                '${formatRupees(check.totalPaise!, decimals: true)}'
                '${check.taxIncluded ? ' (tax already in the prices)' : ''}.',
                style: CoinedText.body.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
    }
    final off = check.differencePaise!;
    return CoinedNotice(
      text:
          'Doesn\'t add up yet: $parts comes to '
          '${formatRupees(check.totalPaise! - off, decimals: true)}, '
          'the amount paid is ${formatRupees(check.totalPaise!, decimals: true)} '
          '(${formatRupees(off.abs(), decimals: true)} '
          '${off > 0 ? 'short' : 'over'}). Fix an amount, or save anyway: '
          'the amount paid is what counts.',
    );
  }

  Widget _newTxnNote(List<String> missing) {
    if (missing.isNotEmpty) {
      return CoinedNotice(
        icon: Icons.info_outline_rounded,
        text: 'Add the ${missing.join(' and ')} to save a new transaction.',
      );
    }
    final likely = _matches?.where((m) => m.likely).length ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'A new ${_category.toLowerCase()} spend of '
          '${formatRupees(_draft.totalPaise!, decimals: true)} at '
          '${_draft.merchant.trim()}, with this bill attached.',
          style: CoinedText.bodySoft,
        ),
        if (likely > 0) ...[
          const SizedBox(height: CoinedSpace.s2),
          CoinedNotice(
            text:
                '$likely transaction${likely == 1 ? '' : 's'} with the same '
                'amount already ${likely == 1 ? 'is' : 'are'} in coined. '
                'Add the bill to it so the spend isn\'t counted twice.',
          ),
        ],
      ],
    );
  }

  List<Widget> _matchList() {
    final matches = _matches;
    if (matches == null) {
      return const [Center(child: CircularProgressIndicator())];
    }
    if (matches.isEmpty) {
      return const [
        Text(
          'No transactions in the 30 days around the bill.',
          style: CoinedText.bodySoft,
        ),
      ];
    }
    final likely = matches.where((m) => m.likely).toList();
    final others = matches.where((m) => !m.likely).toList();
    return [
      if (likely.isEmpty)
        const Padding(
          padding: EdgeInsets.only(bottom: CoinedSpace.s3),
          child: Text(
            'No transaction has the same amount near this date. Pick one, or '
            'save a new transaction.',
            style: CoinedText.bodySoft,
          ),
        ),
      for (final m in likely) ...[
        _matchRow(m),
        const SizedBox(height: CoinedSpace.s3),
      ],
      if (others.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            4,
            CoinedSpace.s2,
            0,
            CoinedSpace.s2,
          ),
          child: Text(
            likely.isEmpty ? 'Recent' : 'Other recent',
            style: CoinedText.label,
          ),
        ),
        for (final m in others.take(8)) ...[
          _matchRow(m),
          const SizedBox(height: CoinedSpace.s2),
        ],
      ],
    ];
  }

  Widget _matchRow(TxnMatch m) {
    final t = m.txn;
    final chosen = t.id == _chosenId;
    return CoinedCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: Border.all(
        color: chosen ? CoinedColors.violet : Colors.transparent,
        width: 1.5,
      ),
      onTap: () => setState(() => _chosenId = t.id),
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
                  '${_shortDate(t.at)} · ${t.source}',
                  style: CoinedText.caption,
                ),
                if (m.likely) ...[
                  const SizedBox(height: CoinedSpace.s1),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: CoinedColors.gainSoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Likely match · ${m.reason}',
                      style: CoinedText.caption.copyWith(
                        color: CoinedColors.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                if (t.bills.isNotEmpty) ...[
                  const SizedBox(height: CoinedSpace.s1),
                  Text(
                    'Has ${t.bills.length} bill${t.bills.length == 1 ? '' : 's'}',
                    style: CoinedText.caption,
                  ),
                ],
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(formatRupees(-t.amountPaise), style: CoinedText.subheading),
              const SizedBox(height: CoinedSpace.s1),
              Icon(
                chosen
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                size: 20,
                color: chosen ? CoinedColors.violet : CoinedColors.lilac,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _shortDate(DateTime d) {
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
  return '${d.day} ${months[d.month - 1]}, $h:$m ${d.hour < 12 ? 'am' : 'pm'}';
}
