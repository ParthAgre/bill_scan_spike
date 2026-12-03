import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../models/ocr_result.dart';

/// Wraps ML Kit's Latin text recognizer. One instance is kept for the app's
/// life, so the first call is "cold" (model load) and later ones "warm".
class OcrService {
  OcrService._();
  static final OcrService instance = OcrService._();

  final TextRecognizer _recognizer = TextRecognizer(
    script: TextRecognitionScript.latin,
  );

  int _calls = 0;

  /// Number of recognitions done since the app started.
  int get calls => _calls;

  Future<OcrResult> recognize(String imagePath, {String? source}) async {
    final input = InputImage.fromFilePath(imagePath);
    final sw = Stopwatch()..start();
    final recognized = await _recognizer.processImage(input);
    sw.stop();
    _calls++;
    return OcrResult(
      text: recognized.text,
      recognitionMs: sw.elapsedMilliseconds,
      source: source,
      blocks: [
        for (final b in recognized.blocks)
          OcrBlock(
            text: b.text,
            box: _box(b.boundingBox),
            lines: [
              for (final l in b.lines)
                OcrLine(
                  text: l.text,
                  box: _box(l.boundingBox),
                  confidence: l.confidence,
                  angle: l.angle,
                ),
            ],
          ),
      ],
    );
  }

  static OcrBox _box(Rect r) => OcrBox(r.left, r.top, r.right, r.bottom);
}
