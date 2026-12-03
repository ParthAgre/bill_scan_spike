// Pure Dart: no Flutter or ML Kit imports. Everything in lib/parser/ can be
// copied into coined. as is.

/// One recognised text line with its box in image pixels.
class BillLine {
  const BillLine({
    required this.text,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    this.confidence,
    this.angle,
  });

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  /// OCR confidence 0–1, if the recogniser gives one.
  final double? confidence;

  /// Rotation in degrees, if the recogniser gives one.
  final double? angle;

  double get height => bottom - top;
  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;

  /// Reads the line format of the app's OCR fixtures:
  /// `{"text": …, "box": {"l","t","r","b"}, "confidence"?, "angle"?}`.
  factory BillLine.fromJson(Map<String, dynamic> j) {
    final box = j['box'] as Map<String, dynamic>;
    return BillLine(
      text: j['text'] as String,
      left: (box['l'] as num).toDouble(),
      top: (box['t'] as num).toDouble(),
      right: (box['r'] as num).toDouble(),
      bottom: (box['b'] as num).toDouble(),
      confidence: (j['confidence'] as num?)?.toDouble(),
      angle: (j['angle'] as num?)?.toDouble(),
    );
  }

  /// All lines of an OCR fixture (`{"blocks": [{"lines": [...]}]}`).
  static List<BillLine> fromOcrJson(Map<String, dynamic> ocr) => [
    for (final b in ocr['blocks'] as List)
      for (final l in (b as Map<String, dynamic>)['lines'] as List)
        BillLine.fromJson(l as Map<String, dynamic>),
  ];

  @override
  String toString() => 'BillLine("$text" @$left,$top)';
}
