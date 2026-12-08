// Pure Dart. A stand-in for coined.'s transactions, so the bill flow can be
// tried in this test app. It follows the design "coined. · Split by items"
// (8 Dec 2026): a transaction can carry a bill (items, tax and charges, the
// photo) and a split by items. Not coined.'s real schema (this app never
// reads that repo); the data model the design proposes is in
// docs/HANDOFF_COINED.md.

/// How a tax or charge line is shared in a split.
enum ShareRule {
  /// Each person pays it in proportion to what they had (tax, service).
  proportional,

  /// The same amount for everyone in the split (delivery, packaging).
  equal,

  /// The payer alone (a tip they chose to add).
  payer,
}

class TxnItem {
  TxnItem({
    required this.name,
    required this.amountPaise,
    this.qty = 1,
    this.unsure,
  });

  factory TxnItem.fromJson(Map<String, dynamic> j) => TxnItem(
    name: j['name'] as String,
    amountPaise: j['amountPaise'] as int,
    qty: j['qty'] as int? ?? 1,
  );

  String name;
  int amountPaise;

  /// Whole units ("Cold coffee × 3"); 1 when the bill shows none.
  int qty;

  /// Why the reading needs a look; cleared when the user edits it. Not saved.
  String? unsure;

  Map<String, dynamic> toJson() => {
    'name': name,
    'amountPaise': amountPaise,
    'qty': qty,
  };
}

class TxnCharge {
  TxnCharge({
    required this.label,
    required this.amountPaise,
    this.rule = ShareRule.proportional,
    this.included = false,
    this.unsure,
  });

  factory TxnCharge.fromJson(Map<String, dynamic> j) => TxnCharge(
    label: j['label'] as String,
    amountPaise: j['amountPaise'] as int,
    rule: ShareRule.values.byName(j['rule'] as String? ?? 'proportional'),
    included: j['included'] as bool? ?? false,
  );

  String label;

  /// Signed: a discount is negative.
  int amountPaise;
  ShareRule rule;

  /// Tax already inside the item prices: shown, not added to the total.
  bool included;
  String? unsure;

  Map<String, dynamic> toJson() => {
    'label': label,
    'amountPaise': amountPaise,
    'rule': rule.name,
    if (included) 'included': true,
  };
}

/// The bill on a transaction: what was bought, and the photo when it was
/// scanned (kept in the app's own folder, never uploaded).
class TxnBill {
  TxnBill({
    this.imagePath,
    required this.readAt,
    List<TxnItem>? items,
    List<TxnCharge>? charges,
    this.editedAt,
  }) : items = items ?? [],
       charges = charges ?? [];

  factory TxnBill.fromJson(Map<String, dynamic> j) => TxnBill(
    imagePath: j['image'] as String?,
    readAt: DateTime.parse(j['readAt'] as String),
    items: [
      for (final i in j['items'] as List? ?? const [])
        TxnItem.fromJson(i as Map<String, dynamic>),
    ],
    charges: [
      for (final c in j['charges'] as List? ?? const [])
        TxnCharge.fromJson(c as Map<String, dynamic>),
    ],
    editedAt: j['editedAt'] == null
        ? null
        : DateTime.parse(j['editedAt'] as String),
  );

  /// Null for typed items.
  String? imagePath;
  DateTime readAt;
  final List<TxnItem> items;
  final List<TxnCharge> charges;
  DateTime? editedAt;

  bool get scanned => imagePath != null;
  int get itemsPaise => items.fold(0, (s, i) => s + i.amountPaise);

  /// Charges added on top of the items (tax inside the prices left out).
  int get chargesPaise =>
      charges.where((c) => !c.included).fold(0, (s, c) => s + c.amountPaise);
  int get totalPaise => itemsPaise + chargesPaise;
  bool get taxIncluded => charges.any((c) => c.included);

  /// How many fields the phone wasn't sure about.
  int get unsureCount =>
      items.where((i) => i.unsure != null).length +
      charges.where((c) => c.unsure != null).length;

  TxnBill copy() => TxnBill.fromJson(toJson())
    ..items.asMap().forEach((i, it) => it.unsure = items[i].unsure)
    ..charges.asMap().forEach((i, c) => c.unsure = charges[i].unsure);

  Map<String, dynamic> toJson() => {
    'image': imagePath,
    'readAt': readAt.toIso8601String(),
    'items': [for (final i in items) i.toJson()],
    'charges': [for (final c in charges) c.toJson()],
    if (editedAt != null) 'editedAt': editedAt!.toIso8601String(),
  };
}

/// A split by items: who had what. [assign] has one entry per bill item,
/// person id → units (1 each for a shared plate; units for "1 of 3").
class TxnSplit {
  TxnSplit({required this.people, required this.assign, Set<String>? settled})
    : settled = settled ?? {};

  factory TxnSplit.fromJson(Map<String, dynamic> j) => TxnSplit(
    people: [for (final p in j['people'] as List) p as String],
    assign: [
      for (final a in j['assign'] as List)
        {
          for (final e in (a as Map<String, dynamic>).entries)
            e.key: e.value as int,
        },
    ],
    settled: {for (final s in j['settled'] as List? ?? const []) s as String},
  );

  /// Person ids in the split, [me] first.
  final List<String> people;
  final List<Map<String, int>> assign;

  /// People who paid back.
  final Set<String> settled;

  /// Items and assignments lock once a payback exists.
  bool get locked => settled.isNotEmpty;

  Map<String, dynamic> toJson() => {
    'people': people,
    'assign': assign,
    'settled': settled.toList(),
  };
}

/// The user's own id in a split.
const me = 'me';

class Person {
  const Person(this.id, this.name);
  final String id;
  final String name;
  String get initial => id == me ? 'Y' : name.substring(0, 1).toUpperCase();
}

class Txn {
  Txn({
    required this.id,
    required this.merchant,
    required this.amountPaise,
    required this.at,
    required this.source,
    required this.category,
    this.bill,
    this.split,
  });

  factory Txn.fromJson(Map<String, dynamic> j) => Txn(
    id: j['id'] as String,
    merchant: j['merchant'] as String,
    amountPaise: j['amountPaise'] as int,
    at: DateTime.parse(j['at'] as String),
    source: j['source'] as String,
    category: j['category'] as String,
    bill: j['bill'] == null
        ? null
        : TxnBill.fromJson(j['bill'] as Map<String, dynamic>),
    split: j['split'] == null
        ? null
        : TxnSplit.fromJson(j['split'] as Map<String, dynamic>),
  );

  final String id;
  String merchant;

  /// Spending, positive paise (shown with a minus sign).
  int amountPaise;
  DateTime at;

  /// How coined. learnt of it: "UPI · from bank SMS", "Bill scan", "Cash".
  String source;
  String category;
  TxnBill? bill;
  TxnSplit? split;

  /// Made from the bill (not a UPI/SMS payment): its details are the bill's.
  bool get fromBill => source == 'Bill scan' || source == 'Typed';

  Map<String, dynamic> toJson() => {
    'id': id,
    'merchant': merchant,
    'amountPaise': amountPaise,
    'at': at.toIso8601String(),
    'source': source,
    'category': category,
    if (bill != null) 'bill': bill!.toJson(),
    if (split != null) 'split': split!.toJson(),
  };
}

// ---------------------------------------------------------------- matching

/// Within ₹1 and a day of the bill: the payment is almost surely this one.
const clearAmountPaise = 100;
const clearHours = 24;

/// Payments close enough to offer: within 3 days, and an amount within ₹20
/// or 2% (a tip or a rounded UPI amount).
const matchDays = 3;

class TxnMatch {
  const TxnMatch(this.txn, {required this.clear, required this.sameShop});
  final Txn txn;

  /// Same amount (±₹1) within a day.
  final bool clear;

  /// The payment's name shares a word with the shop on the bill.
  final bool sameShop;
}

/// Payments the bill could be for, best first. Payments that already have a
/// bill are left out.
List<TxnMatch> findMatches(
  List<Txn> txns, {
  required int amountPaise,
  required DateTime date,
  String merchant = '',
}) {
  final slack = amountPaise * 2 ~/ 100 > 2000 ? amountPaise * 2 ~/ 100 : 2000;
  final words = _words(merchant);
  final out = <TxnMatch>[];
  for (final t in txns) {
    if (t.bill != null) continue;
    final hours = t.at.difference(date).inMinutes.abs() / 60;
    if (hours > matchDays * 24) continue;
    final diff = (t.amountPaise - amountPaise).abs();
    if (diff > slack) continue;
    final shop = words.isNotEmpty && _words(t.merchant).any(words.contains);
    out.add(
      TxnMatch(
        t,
        clear: diff <= clearAmountPaise && hours <= clearHours,
        sameShop: shop,
      ),
    );
  }
  int score(TxnMatch m) =>
      (m.clear ? 0 : 1000000) +
      (m.sameShop ? 0 : 100000) +
      (m.txn.amountPaise - amountPaise).abs();
  out.sort((a, b) {
    final s = score(a).compareTo(score(b));
    if (s != 0) return s;
    return a.txn.at
        .difference(date)
        .inMinutes
        .abs()
        .compareTo(b.txn.at.difference(date).inMinutes.abs());
  });
  return out;
}

/// The one payment to add the bill to without asking: exactly one candidate,
/// and it is a clear match. Null means "ask: Which payment?" (or none).
TxnMatch? clearMatch(List<TxnMatch> matches) =>
    matches.length == 1 && matches.single.clear ? matches.single : null;

Set<String> _words(String s) => {
  for (final w in s.toLowerCase().split(RegExp(r'[^a-z0-9]+')))
    if (w.length >= 4) w,
};
