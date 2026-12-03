import 'package:bill_scan_spike/models/ocr_result.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('OcrResult survives a JSON round trip (fixture format)', () {
    const result = OcrResult(
      text: 'STAR BAZAAR\nTOTAL 250.00',
      recognitionMs: 412,
      imageWidth: 1200,
      imageHeight: 2400,
      source: 'scan',
      blocks: [
        OcrBlock(
          text: 'STAR BAZAAR',
          box: OcrBox(10, 20, 300, 60),
          lines: [
            OcrLine(
              text: 'STAR BAZAAR',
              box: OcrBox(10, 20, 300, 60),
              confidence: 0.93,
              angle: -0.5,
            ),
          ],
        ),
        OcrBlock(
          text: 'TOTAL 250.00',
          box: OcrBox(10, 900, 1100, 950),
          lines: [
            OcrLine(text: 'TOTAL 250.00', box: OcrBox(10, 900, 1100, 950)),
          ],
        ),
      ],
    );

    final back = OcrResult.fromJson(result.toJson());

    expect(back.text, result.text);
    expect(back.recognitionMs, 412);
    expect(back.imageWidth, 1200);
    expect(back.source, 'scan');
    expect(back.lines, hasLength(2));
    expect(back.lines.first.confidence, 0.93);
    expect(back.lines.first.angle, -0.5);
    expect(back.lines.last.confidence, isNull);
    expect(back.lines.last.box.centerY, 925);
  });
}
