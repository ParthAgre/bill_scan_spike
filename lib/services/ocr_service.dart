import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../models/ocr_result.dart';

/// Wraps ML Kit's Latin text recognizer. One instance is kept for the app's
/// life, so the first call is "cold" (model load) and later ones "warm".
class OcrService {
  OcrService._();
  static final OcrService instance = OcrService._();

  /// How long to keep retrying while Play services downloads the model
  /// (unbundled builds only).
  static const modelWaitLimit = Duration(minutes: 5);

  final TextRecognizer _recognizer = TextRecognizer(
    script: TextRecognitionScript.latin,
  );

  int _calls = 0;

  /// Number of recognitions done since the app started.
  int get calls => _calls;

  /// Time spent waiting for the model download on the first successful call
  /// (unbundled builds); null if no wait was needed.
  int? modelWaitMs;

  Future<OcrResult> recognize(String imagePath, {String? source}) async {
    final input = InputImage.fromFilePath(imagePath);
    final waited = Stopwatch()..start();
    var hadToWait = false;
    while (true) {
      final sw = Stopwatch()..start();
      try {
        final recognized = await _recognizer.processImage(input);
        sw.stop();
        _calls++;
        if (hadToWait) modelWaitMs = waited.elapsedMilliseconds;
        return _convert(recognized, sw.elapsedMilliseconds, source);
      } on PlatformException catch (e) {
        // Unbundled model not ready yet: "Waiting for the text optional
        // module to be downloaded. Please wait."
        final waiting = '${e.message}'.toLowerCase().contains('download');
        if (!waiting || waited.elapsed > modelWaitLimit) rethrow;
        hadToWait = true;
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
  }

  static OcrResult _convert(RecognizedText recognized, int ms, String? source) {
    return OcrResult(
      text: recognized.text,
      recognitionMs: ms,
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
