// Set B: takes a fixed random sample of the Hugging Face receipts, converts
// their labels to our ground-truth format and copies image + label into one
// folder, ready for `adb push`. Laptop only.
//
//   dart run tool/sample_hf.dart [--src DIR] [--out DIR] [--n 300] [--seed 42]
//
// Source: huggingface.co/datasets/devpatel18042004/receipts-invoices-bank-statements
// (licence unspecified). Internal testing only: the output stays in the
// git-ignored data/ folder, is never committed, never goes into coined. and
// is never used to tune or train anything.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:bill_scan_spike/eval/ground_truth.dart';

void main(List<String> args) {
  String opt(String name, String fallback) {
    final i = args.indexOf('--$name');
    return i >= 0 && i + 1 < args.length ? args[i + 1] : fallback;
  }

  final src = opt('src', 'data/hf/extracted/dataset/receipts/output');
  final out = Directory(opt('out', 'data/sets/B'));
  final n = int.parse(opt('n', '300'));
  final seed = int.parse(opt('seed', '42'));

  final labels =
      Directory('$src/labels')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .map((f) => f.uri.pathSegments.last.replaceAll('.json', ''))
          .where((id) => File('$src/images/$id.jpg').existsSync())
          .toList()
        ..sort();
  if (labels.length < n) {
    stderr.writeln('Only ${labels.length} labelled images in $src.');
    exit(1);
  }
  // Fisher–Yates with a fixed seed: the same 300 every time.
  final rnd = Random(seed);
  for (var i = labels.length - 1; i > 0; i--) {
    final j = rnd.nextInt(i + 1);
    final t = labels[i];
    labels[i] = labels[j];
    labels[j] = t;
  }
  final sample = labels.take(n).toList()..sort();

  if (out.existsSync()) out.deleteSync(recursive: true);
  out.createSync(recursive: true);

  final tally = <String, Map<String, int>>{};
  void count(String what, Object? value) {
    final m = tally.putIfAbsent(what, () => {});
    m['$value'] = (m['$value'] ?? 0) + 1;
  }

  var oldDates = 0;
  var addsUp = 0;
  var itemCount = 0;
  for (final id in sample) {
    final raw =
        jsonDecode(File('$src/labels/$id.json').readAsStringSync())
            as Map<String, dynamic>;
    final truth = convert(id, raw);
    if (truth.date == null) oldDates++;
    final items = truth.items.fold(0, (s, i) => s + i.amountPaise);
    final tax = truth.taxes.fold(0, (s, t) => s + t.amountPaise);
    final computed = items - (truth.discountPaise ?? 0) + tax;
    if ((computed - (truth.totalPaise ?? 0)).abs() <= 100) addsUp++;
    itemCount += truth.items.length;

    File('$src/images/$id.jpg').copySync('${out.path}/$id.jpg');
    File('${out.path}/$id.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(truth.toJson()),
    );

    final spec = (raw['layout_spec'] as Map?) ?? const {};
    count('template family', raw['template_family']);
    count('store type', raw['store_type']);
    count('paper', spec['paper_width_class']);
    count('font', spec['font_family']);
    count('printed date format', spec['date_format']);
    count('table style', spec['table_style']);
    count('column order', (spec['column_order'] as List?)?.join(','));
    count('round-off line', spec['round_off_present']);
    count('items per bill', _bucket(truth.items.length));
    count('taxes', [for (final t in truth.taxes) t.label].join('+'));
    for (final a in (raw['augmentations_applied'] as List?) ?? const []) {
      count('augmentation', '$a'.split(':').first);
    }
    final img = File('$src/images/$id.jpg');
    count('image KB', _bucket(img.lengthSync() ~/ 1024, step: 100));
  }

  final summary = StringBuffer()
    ..writeln('Set B sample: $n of ${labels.length} receipts, seed $seed')
    ..writeln(
      'Source: HF devpatel18042004/receipts-invoices-bank-statements '
      '(licence unspecified; internal testing only)',
    )
    ..writeln(
      'Items: $itemCount (${(itemCount / n).toStringAsFixed(1)} per bill)',
    )
    ..writeln(
      'Labels that add up (items − discount + tax = total, ±₹1): '
      '$addsUp / $n',
    )
    ..writeln(
      'Dates before 2000 (left out of the date score; the parser '
      'only accepts 2000–2099): $oldDates / $n',
    );
  for (final e in tally.entries) {
    final sorted = e.value.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    summary.writeln(
      '${e.key}: ${sorted.take(12).map((x) => '${x.key} ${x.value}').join(', ')}',
    );
  }
  File('${out.parent.path}/B_summary.txt').writeAsStringSync('$summary');
  stdout
    ..write(summary)
    ..writeln('Wrote ${out.path}/ (${sample.length} images + labels). Push:')
    ..writeln(
      '  adb push ${out.path}/. '
      '/sdcard/Android/data/com.fyntrest.bill_scan_spike/files/sets/B/',
    );
}

String _bucket(int v, {int step = 5}) {
  final lo = v ~/ step * step;
  return '$lo–${lo + step - 1}';
}

/// One Hugging Face receipt label → our ground truth.
GroundTruth convert(String id, Map<String, dynamic> j) {
  final date = parseIsoDate(j['date']);
  final taxes = <TruthTax>[
    for (final k in ['cgst', 'sgst', 'igst'])
      if ((parsePaise(j[k]) ?? 0) != 0)
        TruthTax(label: k.toUpperCase(), amountPaise: parsePaise(j[k])!),
  ];
  final discount = parsePaise(j['discount']);
  return GroundTruth(
    id: id,
    merchant: j['store_name'] as String?,
    // Real bills are never older than 2000; such labels aren't scored.
    date: date != null && date.year >= 2000 ? date : null,
    totalPaise: parsePaise(j['grand_total']),
    items: [
      for (final i in (j['items'] as List?) ?? const [])
        TruthItem(
          name: (i['name'] as String?) ?? '',
          quantityMilli: parseMilli(i['qty']),
          ratePaise: parsePaise(i['rate']),
          amountPaise: parsePaise(i['amount'])!,
        ),
    ],
    taxes: taxes,
    discountPaise: discount == 0 ? null : discount,
    notes: 'HF synthetic receipt ${j['template_family'] ?? ''}',
  );
}
