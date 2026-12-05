import 'dart:convert';
import 'dart:io';

import '../services/app_files.dart';
import 'ledger.dart';

/// Keeps the mock transactions in the app's own folder
/// (`coined_preview/ledger.json`, bill photos in `coined_preview/bills/`).
/// Nothing leaves the phone.
class LedgerStore {
  LedgerStore._();
  static final instance = LedgerStore._();

  List<Txn>? _txns;

  Future<File> _file() async =>
      File('${(await AppFiles.sub('coined_preview')).path}/ledger.json');

  Future<List<Txn>> load() async {
    if (_txns != null) return _txns!;
    final f = await _file();
    if (await f.exists()) {
      final list = jsonDecode(await f.readAsString()) as List;
      _txns = [for (final j in list) Txn.fromJson(j as Map<String, dynamic>)];
    } else {
      _txns = _seed();
      await _save();
    }
    return _txns!;
  }

  Future<void> _save() async {
    await (await _file()).writeAsString(
      const JsonEncoder.withIndent(
        '  ',
      ).convert([for (final t in _txns!) t.toJson()]),
    );
  }

  /// Copies the photo in (a new file: `File.copy` would keep the scanner's
  /// owner-only mode) and attaches it with the bill's items.
  Future<void> attach(
    Txn txn,
    String imagePath,
    BillAttachment Function(String) make,
  ) async {
    final dir = await AppFiles.sub('coined_preview/bills');
    final to =
        '${dir.path}/${txn.id}_${txn.bills.length + 1}_'
        '${AppFiles.stamp(DateTime.now())}.jpg';
    await File(to).writeAsBytes(await File(imagePath).readAsBytes());
    txn.bills.add(make(to));
    await _save();
  }

  /// Replaces bill [index] of [txn] after the user edited it.
  Future<void> updateBill(Txn txn, int index, BillAttachment bill) async {
    txn.bills[index] = bill;
    await _save();
  }

  /// Takes bill [index] off [txn] and deletes its photo.
  Future<void> removeBill(Txn txn, int index) async {
    final b = txn.bills.removeAt(index);
    final f = File(b.imagePath);
    if (await f.exists()) await f.delete();
    await _save();
  }

  Future<Txn> add(Txn txn) async {
    (await load()).add(txn);
    await _save();
    return txn;
  }

  Future<void> save() => _save();

  /// Starts again from the sample transactions (bill photos are deleted).
  Future<void> reset() async {
    final dir = await AppFiles.sub('coined_preview/bills');
    if (await dir.exists()) await dir.delete(recursive: true);
    _txns = _seed();
    await _save();
  }

  static String newId() => 't${DateTime.now().microsecondsSinceEpoch}';

  /// Sample transactions as coined. would know them from UPI and SMS: some
  /// match the owner's test bills (same amount, near the date), some don't.
  static List<Txn> _seed() => [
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
      id: 's6',
      merchant: 'Zepto',
      amountPaise: 61250,
      at: DateTime(2026, 11, 30, 10, 15),
      source: 'UPI',
      category: 'Groceries',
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
