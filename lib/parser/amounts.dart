// Pure Dart. Money is integer paise, parsed from strings, never via double.

/// A number found in a line of bill text.
class NumberToken {
  const NumberToken({
    required this.text,
    required this.milli,
    required this.decimals,
    required this.start,
    required this.end,
  });

  /// The text as printed, e.g. "1,234.50".
  final String text;

  /// The exact value × 1000 ("1,234.50" → 1234500, "1.250" → 1250, "-10" →
  /// -10000). Three decimals cover quantities such as "1.250 kg".
  final int milli;

  /// Digits after the decimal point (0 for "3").
  final int decimals;

  final int start;
  final int end;

  bool get negative => milli < 0;

  /// The value in paise, truncating a third decimal (an amount never has one).
  int get paise => milli ~/ 10;

  /// Looks like a printed amount: exactly two decimals.
  bool get isMoney => decimals == 2;

  /// A plain whole number up to 3 digits ("2", "12"): a quantity or a serial.
  bool get isSmallInteger =>
      decimals == 0 && !text.contains(',') && milli.abs() < 1000000;

  @override
  String toString() => 'NumberToken($text)';
}

// Digits with optional grouping commas ("1,23,456" or "123,456") and up to 3
// decimals; an optional leading "-"/"−" or trailing "-" marks a negative.
// Lookarounds stop numbers glued to letters ("500g", "GSTIN27…") or followed
// by "%" (a rate, not an amount).
final _number = RegExp(
  r'(?<![A-Za-z0-9,])(?<!\d\.)([-−]\s?)?(\d{1,3}(?:,\d{2,3})+|\d+)(?:\.(\d{1,3}))?(-(?!\d))?(?![A-Za-z0-9%]|\.\d)',
);

// A run of digits possibly containing O/o read in place of 0, not touching
// letters on either side ("1O5.0O" but not "TOTAL").
final _digitLike = RegExp(r'(?<![A-Za-z])[\dOo][\dOo,.]*[\dOo](?![A-Za-z])');

// Two decimals where a 0 was read as "e" in a monospace font ("285.0e",
// "165.e0"). Only right after a decimal point, so words are left alone.
final _eDecimals = RegExp(r'(?<![A-Za-z\d.])(\d+\.)([\de]{2})(?![A-Za-z\d])');

/// Repairs O/o read in place of 0 inside numbers ("1O5.0O" → "105.00"), and
/// e read as 0 in the two decimals ("285.0e" → "285.00"). Only runs with at
/// least two real digits are touched, so words are left alone.
String repairDigits(String text) => text
    .replaceAllMapped(_digitLike, (m) {
      final run = m.group(0)!;
      final digits = RegExp(r'\d').allMatches(run).length;
      return digits >= 2 ? run.replaceAll(RegExp('[Oo]'), '0') : run;
    })
    .replaceAllMapped(
      _eDecimals,
      (m) => m[2]!.contains(RegExp(r'\d'))
          ? '${m[1]}${m[2]!.replaceAll('e', '0')}'
          : m[0]!,
    );

// "₹140.00" read as "E140.00"/"F140.00"/"T140.00"/"Z140.00", or "Rs140.00" glued: blank the
// prefix so the amount is not taken as glued to a word.
final _currencyPrefix = RegExp(
  r'(?<![A-Za-z])(?:Rs\.?|RS\.?|INR|₹|[EFTXZ])\s?(?=\d[\d,]*\.\d{2}(?!\d))',
);
// "43 .69" or "43. 69": a space next to the decimal point.
final _spacedPoint = RegExp(r'(\d) ?\. ?(\d{2})(?![\d.])');
// "17-92": the decimal point read as a hyphen. Not inside longer runs such as
// card or reference numbers ("7254-2612…") or dates ("02-12-26").
final _hyphenPoint = RegExp(r'(?<![\d\-])(\d{1,6})-(\d{2})(?![\d\-])');

/// Fixes OCR damage around amounts: letter-for-digit errors, a misread
/// currency sign glued to the number, and a decimal point read as a space or
/// hyphen.
String normalizeAmounts(String text) => repairDigits(text)
    .replaceAllMapped(_currencyPrefix, (m) => ' ' * m.group(0)!.length)
    .replaceAllMapped(_spacedPoint, (m) => '${m[1]}.${m[2]}')
    .replaceAllMapped(_hyphenPoint, (m) => '${m[1]}.${m[2]}');

/// Every number in [text], left to right. Percentages ("2.5%") and numbers
/// glued to letters ("500g", "1kg") are skipped. Positions refer to
/// [normalizeAmounts] of [text].
List<NumberToken> findNumbers(String text) {
  final repaired = normalizeAmounts(text);
  final tokens = <NumberToken>[];
  for (final m in _number.allMatches(repaired)) {
    final whole = int.parse(m.group(2)!.replaceAll(',', ''));
    final frac = m.group(3) ?? '';
    final milli =
        whole * 1000 + (frac.isEmpty ? 0 : int.parse(frac.padRight(3, '0')));
    final negative = m.group(1) != null || m.group(4) != null;
    tokens.add(
      NumberToken(
        text: m.group(0)!.trim(),
        milli: negative ? -milli : milli,
        decimals: frac.length,
        start: m.start,
        end: m.end,
      ),
    );
  }
  return tokens;
}

/// The amount of a line: its rightmost two-decimal number if it has one,
/// else its rightmost number. Null if the line has no number.
NumberToken? rightmostAmount(String text) {
  final nums = findNumbers(text);
  if (nums.isEmpty) return null;
  final money = nums.where((n) => n.isMoney);
  return money.isNotEmpty ? money.last : nums.last;
}

/// A percentage in [text] ("@2.5%", "2.5 %"), × 100 (2.5% → 250).
int? findPercent(String text) {
  final m = RegExp(r'(\d{1,2})(?:\.(\d{1,2}))?\s?%').firstMatch(text);
  if (m == null) return null;
  return int.parse(m.group(1)!) * 100 +
      int.parse((m.group(2) ?? '').padRight(2, '0'));
}

/// 55200 → "552.00"; −1000 → "-10.00".
String formatPaise(int paise) {
  final sign = paise < 0 ? '-' : '';
  final abs = paise.abs();
  return '$sign${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}
