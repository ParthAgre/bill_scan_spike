// Pure Dart. Indian bills write dates day first.

/// A date (and optional time) found on a bill.
class BillDate {
  const BillDate(this.year, this.month, this.day, {this.hour, this.minute});

  final int year;
  final int month;
  final int day;
  final int? hour;
  final int? minute;

  bool get hasTime => hour != null;

  /// "2026-12-02".
  String get isoDate =>
      '${year.toString().padLeft(4, '0')}-${_two(month)}-${_two(day)}';

  @override
  String toString() =>
      hasTime ? '$isoDate ${_two(hour!)}:${_two(minute!)}' : isoDate;

  @override
  bool operator ==(Object other) =>
      other is BillDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);
}

String _two(int n) => n.toString().padLeft(2, '0');

const _months = {
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'sept': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

// dd/mm/yy, dd-mm-yyyy, dd.mm.yyyy (one separator kind per date).
final _numeric = RegExp(
  r'(?<!\d)(\d{1,2})([/\-.])(\d{1,2})\2(\d{4}|\d{2})(?!\d)',
);
// yyyy-mm-dd (some POS systems).
final _iso = RegExp(r'(?<!\d)(\d{4})-(\d{1,2})-(\d{1,2})(?!\d)');
// dd MMM yyyy, dd-MMM-yy, dd MMM, yyyy.
final _named = RegExp(
  r'(?<!\d)(\d{1,2})[\s\-/.]*([A-Za-z]{3,9})[\s\-/.,]*(\d{4}|\d{2})(?!\d)',
);
// MMM dd, yyyy.
final _namedFirst = RegExp(
  r'\b([A-Za-z]{3,9})[\s\-.]*(\d{1,2})(?:st|nd|rd|th)?,?[\s\-.]*(\d{4})(?!\d)',
);
// 18:42, 6:42 PM, 18:42:05, 6.42 PM. A dot counts only with AM/PM, so an
// amount such as "13.40" is never a time.
final _time = RegExp(
  r'(?<![\d.])(\d{1,2})(?::(\d{2})(?::\d{2})?\s?([AaPp]\.?[Mm]\.?)?|\.(\d{2})\s?([AaPp]\.?[Mm]\.?))(?![\d])',
);

int _year(String y) => y.length == 2 ? 2000 + int.parse(y) : int.parse(y);

int? _month(String name) {
  final key = name.toLowerCase();
  return _months[key] ?? _months[key.length >= 3 ? key.substring(0, 3) : key];
}

bool _valid(int y, int m, int d) {
  if (y < 2000 || y > 2099 || m < 1 || m > 12 || d < 1) return false;
  const days = [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  if (d > days[m - 1]) return false;
  if (m == 2 && d == 29) {
    final leap = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;
    if (!leap) return false;
  }
  return true;
}

/// [text] with every date and time replaced by spaces, so their digits are
/// not read as amounts.
String maskDatesAndTimes(String text) {
  var out = text;
  for (final re in [_iso, _numeric, _named, _namedFirst, _time]) {
    out = out.replaceAllMapped(re, (m) {
      // A "dd MMM yy" look-alike that isn't a month ("2 Pcs 10") stays.
      if (re == _named && _month(m.group(2)!) == null) return m.group(0)!;
      if (re == _namedFirst && _month(m.group(1)!) == null) return m.group(0)!;
      return ' ' * m.group(0)!.length;
    });
  }
  return out;
}

/// Every valid date in [text], left to right, each with the first time
/// printed after it on the same line (if any).
List<BillDate> findDates(String text) {
  final found = <(int, BillDate)>[];
  void add(int at, int end, int y, int m, int d) {
    if (!_valid(y, m, d)) return;
    final t = _time.firstMatch(text.substring(end));
    int? hour;
    int? minute;
    if (t != null) {
      var h = int.parse(t.group(1)!);
      final min = int.parse(t.group(2) ?? t.group(4)!);
      final ampm = (t.group(3) ?? t.group(5))?.toLowerCase().replaceAll(
        '.',
        '',
      );
      if (ampm == 'pm' && h < 12) h += 12;
      if (ampm == 'am' && h == 12) h = 0;
      if (h < 24 && min < 60) {
        hour = h;
        minute = min;
      }
    }
    found.add((at, BillDate(y, m, d, hour: hour, minute: minute)));
  }

  for (final m in _iso.allMatches(text)) {
    add(
      m.start,
      m.end,
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }
  for (final m in _numeric.allMatches(text)) {
    // Skip the tail of an ISO date already taken.
    if (found.any((f) => f.$1 <= m.start && m.start < f.$1 + 10)) continue;
    add(
      m.start,
      m.end,
      _year(m.group(4)!),
      int.parse(m.group(3)!),
      int.parse(m.group(1)!),
    );
  }
  for (final m in _named.allMatches(text)) {
    final month = _month(m.group(2)!);
    if (month == null) continue;
    add(m.start, m.end, _year(m.group(3)!), month, int.parse(m.group(1)!));
  }
  for (final m in _namedFirst.allMatches(text)) {
    final month = _month(m.group(1)!);
    if (month == null) continue;
    add(m.start, m.end, int.parse(m.group(3)!), month, int.parse(m.group(2)!));
  }
  found.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final f in found) f.$2];
}
