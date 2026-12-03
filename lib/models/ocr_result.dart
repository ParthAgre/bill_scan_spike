// Plain OCR data, free of Flutter and ML Kit types, so the bill parser
// (lib/parser/, Phase 2) and its JSON test fixtures don't depend on the plugin.

/// An axis-aligned box in image pixels (upright image).
class OcrBox {
  const OcrBox(this.left, this.top, this.right, this.bottom);

  final double left;
  final double top;
  final double right;
  final double bottom;

  double get width => right - left;
  double get height => bottom - top;
  double get centerY => (top + bottom) / 2;

  Map<String, dynamic> toJson() => {
    'l': left,
    't': top,
    'r': right,
    'b': bottom,
  };

  factory OcrBox.fromJson(Map<String, dynamic> j) => OcrBox(
    (j['l'] as num).toDouble(),
    (j['t'] as num).toDouble(),
    (j['r'] as num).toDouble(),
    (j['b'] as num).toDouble(),
  );
}

class OcrLine {
  const OcrLine({
    required this.text,
    required this.box,
    this.confidence,
    this.angle,
  });

  final String text;
  final OcrBox box;

  /// 0–1, as given by ML Kit; null when the API doesn't return one.
  final double? confidence;

  /// Rotation in degrees, as given by ML Kit; null when not returned.
  final double? angle;

  Map<String, dynamic> toJson() => {
    'text': text,
    'box': box.toJson(),
    'confidence': ?confidence,
    'angle': ?angle,
  };

  factory OcrLine.fromJson(Map<String, dynamic> j) => OcrLine(
    text: j['text'] as String,
    box: OcrBox.fromJson(j['box'] as Map<String, dynamic>),
    confidence: (j['confidence'] as num?)?.toDouble(),
    angle: (j['angle'] as num?)?.toDouble(),
  );
}

class OcrBlock {
  const OcrBlock({required this.text, required this.box, required this.lines});

  final String text;
  final OcrBox box;
  final List<OcrLine> lines;

  Map<String, dynamic> toJson() => {
    'text': text,
    'box': box.toJson(),
    'lines': [for (final l in lines) l.toJson()],
  };

  factory OcrBlock.fromJson(Map<String, dynamic> j) => OcrBlock(
    text: j['text'] as String,
    box: OcrBox.fromJson(j['box'] as Map<String, dynamic>),
    lines: [
      for (final l in j['lines'] as List)
        OcrLine.fromJson(l as Map<String, dynamic>),
    ],
  );
}

class OcrResult {
  const OcrResult({
    required this.text,
    required this.blocks,
    required this.recognitionMs,
    this.imageWidth,
    this.imageHeight,
    this.source,
  });

  final String text;
  final List<OcrBlock> blocks;

  /// Time spent in TextRecognizer.processImage, in milliseconds.
  final int recognitionMs;

  /// Upright image size in pixels, if known.
  final int? imageWidth;
  final int? imageHeight;

  /// 'scan' (document scanner) or 'raw' (gallery photo).
  final String? source;

  List<OcrLine> get lines => [for (final b in blocks) ...b.lines];

  OcrResult withImageSize(int width, int height) => OcrResult(
    text: text,
    blocks: blocks,
    recognitionMs: recognitionMs,
    imageWidth: width,
    imageHeight: height,
    source: source,
  );

  Map<String, dynamic> toJson() => {
    'text': text,
    'recognitionMs': recognitionMs,
    'imageWidth': ?imageWidth,
    'imageHeight': ?imageHeight,
    'source': ?source,
    'blocks': [for (final b in blocks) b.toJson()],
  };

  factory OcrResult.fromJson(Map<String, dynamic> j) => OcrResult(
    text: j['text'] as String,
    recognitionMs: (j['recognitionMs'] as num?)?.toInt() ?? 0,
    imageWidth: (j['imageWidth'] as num?)?.toInt(),
    imageHeight: (j['imageHeight'] as num?)?.toInt(),
    source: j['source'] as String?,
    blocks: [
      for (final b in j['blocks'] as List)
        OcrBlock.fromJson(b as Map<String, dynamic>),
    ],
  );
}
