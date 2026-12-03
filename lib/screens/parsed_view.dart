import 'package:flutter/material.dart';

import '../models/ocr_result.dart';
import '../parser/bill_parser.dart';

/// The parser's input from the app's OCR result.
List<BillLine> billLinesOf(OcrResult ocr) => [
  for (final l in ocr.lines)
    BillLine(
      text: l.text,
      left: l.box.left,
      top: l.box.top,
      right: l.box.right,
      bottom: l.box.bottom,
      confidence: l.confidence,
      angle: l.angle,
    ),
];

/// 55200 → "₹552.00"; −80 → "−₹0.80" (typographic minus).
String _rupees(int paise) =>
    paise < 0 ? '−₹${formatPaise(-paise)}' : '₹${formatPaise(paise)}';

/// The parsed bill: fields, items, taxes and the sum check. Unsure values are
/// highlighted and always carry their reason in words (never colour alone).
class ParsedView extends StatelessWidget {
  const ParsedView({super.key, required this.bill});

  final ParsedBill bill;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final check = bill.sumCheck;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _SumCheckCard(check: check),
        const SizedBox(height: 8),
        _FieldTile(label: 'Merchant', field: bill.merchant, show: (v) => v),
        _FieldTile(label: 'Date', field: bill.date, show: (v) => v.toString()),
        _FieldTile(label: 'Total', field: bill.total, show: _rupees),
        const Divider(),
        Text(
          'Items (${bill.items.length})',
          style: theme.textTheme.titleMedium,
        ),
        for (final r in bill.itemReasons) _Unsure(r),
        for (final item in bill.items) _ItemTile(item: item),
        if (bill.items.isEmpty) const Text('No items found.'),
        const Divider(),
        Text('Tax lines', style: theme.textTheme.titleMedium),
        for (final t in bill.taxes)
          _Row(
            label:
                '${t.label}${t.rateBasisPoints == null ? '' : ' @ ${t.rateBasisPoints! / 100}%'}',
            value: _rupees(t.amountPaise),
            reasons: t.reasons,
          ),
        if (bill.taxes.isEmpty) const Text('None found.'),
        const Divider(),
        _FieldTile(label: 'Subtotal', field: bill.subtotal, show: _rupees),
        _FieldTile(label: 'Discount', field: bill.discount, show: _rupees),
        _FieldTile(label: 'Round-off', field: bill.roundOff, show: _rupees),
      ],
    );
  }
}

class _SumCheckCard extends StatelessWidget {
  const _SumCheckCard({required this.check});

  final SumCheck check;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final String title;
    final Color colour;
    if (!check.ran) {
      title = 'Sum check: not possible (${check.note})';
      colour = scheme.surfaceContainerHighest;
    } else if (check.passed) {
      title =
          'Sum check: passed (difference ${_rupees(check.differencePaise!)})';
      colour = scheme.primaryContainer;
    } else {
      title = 'Sum check: FAILED, off by ${_rupees(check.differencePaise!)}';
      colour = scheme.errorContainer;
    }
    final items = check.itemsPaise;
    return Card(
      color: colour,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            if (items != null && check.totalPaise != null)
              Text(
                'items ${_rupees(items)}'
                '${check.mode == TaxMode.added ? ' + tax ${_rupees(check.taxPaise)}' : ''}'
                '${check.discountInPrices ? '' : ' − discount ${_rupees(check.discountPaise)}'}'
                ' + round-off ${_rupees(check.roundOffPaise)}'
                ' vs total ${_rupees(check.totalPaise!)}',
              ),
            if (check.ran && check.note != null) Text(check.note!),
          ],
        ),
      ),
    );
  }
}

class _FieldTile<T> extends StatelessWidget {
  const _FieldTile({
    required this.label,
    required this.field,
    required this.show,
  });

  final String label;
  final Field<T> field;
  final String Function(T) show;

  @override
  Widget build(BuildContext context) {
    final value = field.value;
    return _Row(
      label: label,
      value: value == null ? 'not found' : show(value),
      reasons: field.reasons,
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item});

  final BillItem item;

  @override
  Widget build(BuildContext context) {
    final q = item.quantityMilli;
    final qty = q == null ? '' : '${q % 1000 == 0 ? q ~/ 1000 : q / 1000} × ';
    final rate = item.ratePaise == null ? '' : _rupees(item.ratePaise!);
    return _Row(
      label: item.name.isEmpty ? '(no name)' : item.name,
      detail: [
        if (qty.isNotEmpty || rate.isNotEmpty) '$qty$rate',
        ...item.notes,
      ].join(' · '),
      value: _rupees(item.amountPaise),
      reasons: item.reasons,
    );
  }
}

/// One label/value line; highlighted with its reasons when unsure.
class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.value,
    required this.reasons,
    this.detail = '',
  });

  final String label;
  final String value;
  final String detail;
  final List<String> reasons;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final unsure = reasons.isNotEmpty;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: unsure ? scheme.errorContainer : null,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(label)),
              const SizedBox(width: 8),
              Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
          if (detail.isNotEmpty)
            Text(detail, style: Theme.of(context).textTheme.bodySmall),
          for (final r in reasons) _Unsure(r),
        ],
      ),
    );
  }
}

class _Unsure extends StatelessWidget {
  const _Unsure(this.reason);

  final String reason;

  @override
  Widget build(BuildContext context) => Text(
    'Unsure: $reason',
    style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
  );
}
