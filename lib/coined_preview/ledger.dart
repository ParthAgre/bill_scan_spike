// Pure Dart. A stand-in for coined.'s transactions, so the bill flow can be
// tried in this test app: a transaction can carry bill images and the bill's
// items. Not coined.'s real schema (this app never reads that repo).

class BillAttachment {
  BillAttachment({
    required this.imagePath,
    required this.addedAt,
    this.items = const [],
    this.taxes = const [],
    this.totalPaise,
    this.discountPaise = 0,
    this.roundOffPaise = 0,
    this.editedAt,
  });

  factory BillAttachment.fromJson(Map<String, dynamic> j) => BillAttachment(
    imagePath: j['image'] as String,
    addedAt: DateTime.parse(j['addedAt'] as String),
    items: [
      for (final i in (j['items'] as List? ?? const []))
        (name: i['name'] as String, amountPaise: i['amountPaise'] as int),
    ],
    taxes: [
      for (final t in (j['taxes'] as List? ?? const []))
        (label: t['label'] as String, amountPaise: t['amountPaise'] as int),
    ],
    totalPaise: j['totalPaise'] as int?,
    discountPaise: j['discountPaise'] as int? ?? 0,
    roundOffPaise: j['roundOffPaise'] as int? ?? 0,
    editedAt: j['editedAt'] == null
        ? null
        : DateTime.parse(j['editedAt'] as String),
  );

  /// The photo, copied into the app's own folder (never the gallery).
  final String imagePath;
  final DateTime addedAt;
  final List<({String name, int amountPaise})> items;
  final List<({String label, int amountPaise})> taxes;

  /// The total printed on the bill (it may differ from the transaction's
  /// amount, e.g. a tip or a split).
  final int? totalPaise;

  /// Kept so the bill still adds up when it is opened again to edit.
  final int discountPaise;
  final int roundOffPaise;

  /// When the user last changed what was read (null: never).
  final DateTime? editedAt;

  Map<String, dynamic> toJson() => {
    'image': imagePath,
    'addedAt': addedAt.toIso8601String(),
    'items': [
      for (final i in items) {'name': i.name, 'amountPaise': i.amountPaise},
    ],
    'taxes': [
      for (final t in taxes) {'label': t.label, 'amountPaise': t.amountPaise},
    ],
    'totalPaise': totalPaise,
    'discountPaise': discountPaise,
    'roundOffPaise': roundOffPaise,
    if (editedAt != null) 'editedAt': editedAt!.toIso8601String(),
  };
}

class Txn {
  Txn({
    required this.id,
    required this.merchant,
    required this.amountPaise,
    required this.at,
    required this.source,
    required this.category,
    List<BillAttachment>? bills,
  }) : bills = bills ?? [];

  factory Txn.fromJson(Map<String, dynamic> j) => Txn(
    id: j['id'] as String,
    merchant: j['merchant'] as String,
    amountPaise: j['amountPaise'] as int,
    at: DateTime.parse(j['at'] as String),
    source: j['source'] as String,
    category: j['category'] as String,
    bills: [
      for (final b in (j['bills'] as List? ?? const []))
        BillAttachment.fromJson(b as Map<String, dynamic>),
    ],
  );

  final String id;
  String merchant;

  /// Spending, positive paise (shown with a minus sign).
  int amountPaise;
  DateTime at;

  /// How coined. learnt of it: "UPI · HDFC ••••2418", "SMS", "Bill scan".
  String source;
  String category;
  final List<BillAttachment> bills;

  Map<String, dynamic> toJson() => {
    'id': id,
    'merchant': merchant,
    'amountPaise': amountPaise,
    'at': at.toIso8601String(),
    'source': source,
    'category': category,
    'bills': [for (final b in bills) b.toJson()],
  };
}

/// A transaction offered for "Add to existing", with why it was offered.
class TxnMatch {
  const TxnMatch(this.txn, {required this.likely, required this.reason});

  final Txn txn;

  /// Same amount (within ₹1) and within [matchDays] of the bill's date.
  final bool likely;
  final String reason;
}

/// How far apart a bill and its payment may be dated (a bill paid later by
/// UPI, or logged from SMS the next day).
const matchDays = 3;

/// Transactions to offer for a bill: likely matches first (same amount within
/// ₹1, close in date; the closest date first), then the other transactions of
/// the [recentDays] around the bill's date, newest first.
List<TxnMatch> rankMatches(
  List<Txn> txns, {
  required int? amountPaise,
  required DateTime? date,
  int recentDays = 30,
}) {
  final likely = <(Txn, int)>[];
  final others = <Txn>[];
  for (final t in txns) {
    final days = date == null
        ? null
        : t.at.difference(date).inMinutes.abs() / (60 * 24);
    final sameAmount =
        amountPaise != null && (t.amountPaise - amountPaise).abs() <= 100;
    if (sameAmount && (days == null || days <= matchDays)) {
      likely.add((t, days == null ? 0 : (days * 24 * 60).round()));
    } else if (days == null || days <= recentDays) {
      others.add(t);
    }
  }
  likely.sort((a, b) => a.$2.compareTo(b.$2));
  others.sort((a, b) => b.at.compareTo(a.at));
  return [
    for (final (t, _) in likely)
      TxnMatch(t, likely: true, reason: 'Same amount, ${_when(t.at, date)}'),
    for (final t in others) TxnMatch(t, likely: false, reason: ''),
  ];
}

String _when(DateTime at, DateTime? date) {
  if (date == null) return 'date not read';
  final days = DateTime(
    at.year,
    at.month,
    at.day,
  ).difference(DateTime(date.year, date.month, date.day)).inDays;
  return switch (days) {
    0 => 'same day',
    1 => 'a day after the bill',
    -1 => 'a day before the bill',
    > 0 => '$days days after the bill',
    _ => '${-days} days before the bill',
  };
}
