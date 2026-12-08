import 'dart:convert';
import 'dart:io';

import '../services/app_files.dart';
import 'ledger.dart';

/// Keeps the mock transactions in the app's own folder
/// (`coined_preview/ledger_v2.json`, bill photos in `coined_preview/bills/`).
/// Nothing leaves the phone.
class LedgerStore {
  LedgerStore._();
  static final instance = LedgerStore._();

  List<Txn>? _txns;

  /// Merchants whose "Add bill" chip the user dismissed.
  final Set<String> _noChip = {};

  /// Friends you can split with (coined.'s contacts would be here).
  static const friends = [
    Person('riya', 'Riya'),
    Person('kabir', 'Kabir'),
    Person('aditi', 'Aditi'),
    Person('sameer', 'Sameer'),
  ];

  static Person person(String id) => id == me
      ? const Person(me, 'You')
      : friends.firstWhere((p) => p.id == id, orElse: () => Person(id, id));

  Future<File> _file() async =>
      File('${(await AppFiles.sub('coined_preview')).path}/ledger_v2.json');

  Future<List<Txn>> load() async {
    if (_txns != null) return _txns!;
    final f = await _file();
    if (await f.exists()) {
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      _txns = [
        for (final t in j['txns'] as List)
          Txn.fromJson(t as Map<String, dynamic>),
      ];
      _noChip.addAll([for (final m in j['noChip'] as List? ?? []) m as String]);
    } else {
      _txns = seed();
      await save();
    }
    return _txns!;
  }

  Future<void> save() async {
    await (await _file()).writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'txns': [for (final t in _txns!) t.toJson()],
        'noChip': _noChip.toList(),
      }),
    );
  }

  /// Copies the photo into the app's folder (a new file: `File.copy` would
  /// keep the scanner's owner-only mode) and returns the copy's path.
  Future<String> keepPhoto(String imagePath, String txnId) async {
    final dir = await AppFiles.sub('coined_preview/bills');
    final to = '${dir.path}/${txnId}_${AppFiles.stamp(DateTime.now())}.jpg';
    await File(to).writeAsBytes(await File(imagePath).readAsBytes());
    return to;
  }

  Future<Txn> add(Txn txn) async {
    (await load()).add(txn);
    await save();
    return txn;
  }

  Future<void> delete(Txn txn) async {
    await removeBill(txn);
    (await load()).removeWhere((t) => t.id == txn.id);
    await save();
  }

  /// Takes the bill (items and photo) off [txn]; the payment stays. A split
  /// by items goes with it.
  Future<void> removeBill(Txn txn) async {
    final path = txn.bill?.imagePath;
    txn
      ..bill = null
      ..split = null;
    if (path != null) {
      final f = File(path);
      if (await f.exists()) await f.delete();
    }
    await save();
  }

  bool showsAddBill(Txn t) =>
      t.bill == null &&
      const {'Food', 'Groceries', 'Shopping'}.contains(t.category) &&
      !_noChip.contains(t.merchant.toLowerCase());

  Future<void> hideAddBill(String merchant) async {
    _noChip.add(merchant.toLowerCase());
    await save();
  }

  /// Starts again from the sample transactions (bill photos are deleted).
  Future<void> reset() async {
    final dir = await AppFiles.sub('coined_preview/bills');
    if (await dir.exists()) await dir.delete(recursive: true);
    _noChip.clear();
    _txns = seed();
    await save();
  }

  static String newId() => 't${DateTime.now().microsecondsSinceEpoch}';

  /// Sample transactions as coined. would know them from UPI and SMS: the
  /// design's (Fresh Basket, Chai Kona Café split with Riya and Kabir) and
  /// some that match the owner's test bills (same amount, near the date).
  static List<Txn> seed() => [
    Txn(
      id: 'fb',
      merchant: 'Fresh Basket Mart',
      amountPaise: 214800,
      at: DateTime(2026, 12, 7, 18, 12),
      source: 'UPI · from bank SMS',
      category: 'Groceries',
    ),
    Txn(
      id: 'fb2',
      merchant: 'UPI to FRESHBASKET01',
      amountPaise: 215000,
      at: DateTime(2026, 12, 6, 19, 40),
      source: 'UPI · from bank SMS',
      category: 'Groceries',
    ),
    Txn(
      id: 'ck',
      merchant: 'Chai Kona Café',
      amountPaise: 138600,
      at: DateTime(2026, 12, 7, 13, 42),
      source: 'UPI · SMS matched',
      category: 'Food',
      bill: TxnBill(
        readAt: DateTime(2026, 12, 7, 13, 50),
        items: [
          TxnItem(name: 'Paneer tikka sandwich', amountPaise: 24000),
          TxnItem(name: 'Cold coffee', amountPaise: 48000, qty: 3),
          TxnItem(name: 'Masala fries', amountPaise: 18000),
          TxnItem(name: 'Veg club sandwich', amountPaise: 22000),
          TxnItem(name: 'Lemon iced tea', amountPaise: 14000),
        ],
        charges: [
          TxnCharge(label: 'Service charge 5%', amountPaise: 6300),
          TxnCharge(label: 'CGST 2.5%', amountPaise: 3150),
          TxnCharge(label: 'SGST 2.5%', amountPaise: 3150),
        ],
      ),
      split: TxnSplit(
        people: [me, 'riya', 'kabir'],
        assign: [
          {'riya': 1},
          {me: 1, 'riya': 1, 'kabir': 1},
          {me: 1, 'riya': 1, 'kabir': 1},
          {'kabir': 1},
          {me: 1},
        ],
      ),
    ),
    Txn(
      id: 'ub',
      merchant: 'Uber',
      amountPaise: 24000,
      at: DateTime(2026, 12, 8, 9, 10),
      source: 'UPI · from bank SMS',
      category: 'Travel',
    ),
    Txn(
      id: 's1',
      merchant: 'Frullato',
      amountPaise: 33000,
      at: DateTime(2026, 12, 4, 14, 5),
      source: 'UPI · HDFC ••••2418',
      category: 'Food',
    ),
    Txn(
      id: 's2',
      merchant: 'Chai Point',
      amountPaise: 6000,
      at: DateTime(2026, 12, 4, 11, 20),
      source: 'UPI',
      category: 'Food',
    ),
    Txn(
      id: 's3',
      merchant: 'Swiggy',
      amountPaise: 45800,
      at: DateTime(2026, 12, 3, 20, 41),
      source: 'UPI · HDFC ••••2418',
      category: 'Food',
    ),
    Txn(
      id: 's4',
      merchant: 'RELIANCE RETAIL',
      amountPaise: 81138,
      at: DateTime(2026, 12, 2, 9, 37),
      source: 'UPI · Paytm',
      category: 'Groceries',
    ),
    Txn(
      id: 's5',
      merchant: 'Indian Oil',
      amountPaise: 120000,
      at: DateTime(2026, 12, 1, 18, 2),
      source: 'SMS',
      category: 'Fuel',
    ),
    Txn(
      id: 's7',
      merchant: 'MASKAWALA',
      amountPaise: 14000,
      at: DateTime(2026, 11, 26, 17, 28),
      source: 'UPI · HDFC ••••2418',
      category: 'Food',
    ),
  ];
}
