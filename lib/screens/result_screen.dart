import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../coined_preview/review_bill_screen.dart';
import '../eval/ground_truth.dart';
import '../models/ocr_result.dart';
import '../parser/bill_parser.dart';
import 'parsed_view.dart';
import '../services/app_files.dart';
import '../services/image_size.dart';
import '../services/ocr_service.dart';

/// Shows one image with ML Kit's boxes, the recognition time, each line's
/// confidence and the raw text.
class ResultScreen extends StatefulWidget {
  const ResultScreen({
    super.key,
    required this.imagePath,
    required this.source,
  });

  final String imagePath;

  /// 'scan' or 'raw'.
  final String source;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  OcrResult? _result;
  Object? _error;
  int _callNumber = 0;
  bool _showLines = true;
  late final FileImage _image = FileImage(File(widget.imagePath));

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      final imageSize = imageProviderSize(_image);
      final ocr = await OcrService.instance.recognize(
        widget.imagePath,
        source: widget.source,
      );
      final call = OcrService.instance.calls;
      final size = await imageSize;
      final result = size == null ? ocr : ocr.withImageSize(size.$1, size.$2);
      if (!mounted) return;
      setState(() {
        _result = result;
        _callNumber = call;
      });
      await AppFiles.logTiming(
        source: widget.source,
        ms: result.recognitionMs,
        callNumber: call,
        lines: result.lines.length,
        width: result.imageWidth,
        height: result.imageHeight,
        modelWaitMs: call == 1 ? OcrService.instance.modelWaitMs : null,
      );
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _saveFixture() async {
    final result = _result;
    if (result == null) return;
    final stamp = AppFiles.stamp(DateTime.now());
    final dir = await AppFiles.sub('fixtures');
    final name = '${stamp}_${widget.source}';
    await File('${dir.path}/$name.json').writeAsString(
      const JsonEncoder.withIndent('  ').convert(result.toJson()),
    );
    await _copyImage('${dir.path}/$name.jpg');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Saved fixtures/$name.json and .jpg')),
    );
  }

  /// Writes a new file rather than using `File.copy`, which keeps the
  /// source's owner-only mode (the document scanner's output is 0600), so
  /// adb could not pull the copy. A new file gets the folder's usual mode.
  Future<void> _copyImage(String to) async =>
      File(to).writeAsBytes(await File(widget.imagePath).readAsBytes());

  /// Copies the image into set A with a draft label from the parser. The
  /// owner corrects the draft on the laptop and saves it as `<id>.json`.
  Future<void> _addToSetA() async {
    final result = _result;
    if (result == null) return;
    final id = 'bill_${AppFiles.stamp(DateTime.now())}';
    final dir = await AppFiles.sub('sets/A');
    final suffix = widget.source == 'scan' ? '.scan.jpg' : '.jpg';
    await _copyImage('${dir.path}/$id$suffix');
    final draft = GroundTruth.draftFrom(
      id,
      _parsed ??= parseBill(billLinesOf(result)),
    );
    await File(
      '${dir.path}/$id.draft.json',
    ).writeAsString(const JsonEncoder.withIndent('  ').convert(draft.toJson()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Saved sets/A/$id$suffix and a draft label. Check the draft '
          'against the paper bill, then save it as $id.json.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.source == 'scan' ? 'Scanned bill' : 'Raw photo'),
          actions: [
            if (result != null)
              IconButton(
                tooltip: 'Add to set A',
                icon: const Icon(Icons.playlist_add),
                onPressed: _addToSetA,
              ),
            if (result != null)
              IconButton(
                tooltip: 'Save as fixture',
                icon: const Icon(Icons.save_alt),
                onPressed: _saveFixture,
              ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Parsed'),
              Tab(text: 'Raw text'),
            ],
          ),
        ),
        floatingActionButton: result == null
            ? null
            : FloatingActionButton.extended(
                backgroundColor: const Color(0xFF756EC3),
                foregroundColor: Colors.white,
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ReviewBillScreen(
                      bill: _parsed ??= parseBill(billLinesOf(result)),
                      imagePath: widget.imagePath,
                    ),
                  ),
                ),
                icon: const Icon(Icons.arrow_forward_rounded),
                label: const Text('Use in coined.'),
              ),
        body: _error != null
            ? Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Recognition failed: $_error'),
              )
            : result == null
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  ParsedView(bill: _parsed ??= parseBill(billLinesOf(result))),
                  _body(context, result),
                ],
              ),
      ),
    );
  }

  ParsedBill? _parsed;

  Widget _body(BuildContext context, OcrResult result) {
    final lines = result.lines;
    final confidences = [
      for (final l in lines)
        if (l.confidence != null) l.confidence!,
    ];
    final avgConf = confidences.isEmpty
        ? null
        : confidences.reduce((a, b) => a + b) / confidences.length;
    final kind = _callNumber == 1 ? 'cold, first call' : 'warm';
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(
          'Recognition: ${result.recognitionMs} ms ($kind) · '
          '${result.blocks.length} blocks · ${lines.length} lines',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Text(
          'Image: ${result.imageWidth ?? '?'} × ${result.imageHeight ?? '?'} px'
          ' · average line confidence: '
          '${avgConf == null ? 'n/a' : avgConf.toStringAsFixed(2)}',
        ),
        if (_callNumber == 1 && OcrService.instance.modelWaitMs != null)
          Text(
            'Waited ${OcrService.instance.modelWaitMs} ms for the model '
            'download (Play services) before this read.',
          ),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('Line boxes')),
            ButtonSegment(value: false, label: Text('Block boxes')),
          ],
          selected: {_showLines},
          onSelectionChanged: (s) => setState(() => _showLines = s.first),
        ),
        const SizedBox(height: 8),
        _ImageWithBoxes(image: _image, result: result, showLines: _showLines),
        const SizedBox(height: 16),
        Text('Lines', style: Theme.of(context).textTheme.titleMedium),
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 48,
                  child: Text(
                    l.confidence == null
                        ? 'n/a'
                        : l.confidence!.toStringAsFixed(2),
                    style: TextStyle(
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: (l.confidence ?? 1) < 0.7
                          ? Theme.of(context).colorScheme.error
                          : null,
                    ),
                  ),
                ),
                Expanded(child: Text(l.text)),
              ],
            ),
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Text('Raw text', style: Theme.of(context).textTheme.titleMedium),
            const Spacer(),
            TextButton.icon(
              icon: const Icon(Icons.copy),
              label: const Text('Copy'),
              onPressed: () =>
                  Clipboard.setData(ClipboardData(text: result.text)),
            ),
          ],
        ),
        SelectableText(
          result.text,
          style: const TextStyle(fontFamily: 'monospace'),
        ),
      ],
    );
  }
}

class _ImageWithBoxes extends StatelessWidget {
  const _ImageWithBoxes({
    required this.image,
    required this.result,
    required this.showLines,
  });

  final ImageProvider image;
  final OcrResult result;
  final bool showLines;

  @override
  Widget build(BuildContext context) {
    final w = result.imageWidth;
    final h = result.imageHeight;
    if (w == null || h == null) return Image(image: image);
    return AspectRatio(
      aspectRatio: w / h,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image(image: image, fit: BoxFit.fill),
          CustomPaint(
            painter: _BoxPainter(
              boxes: showLines
                  ? [for (final l in result.lines) l.box]
                  : [for (final b in result.blocks) b.box],
              imageWidth: w.toDouble(),
              imageHeight: h.toDouble(),
              color: showLines ? Colors.red : Colors.blue,
            ),
          ),
        ],
      ),
    );
  }
}

class _BoxPainter extends CustomPainter {
  _BoxPainter({
    required this.boxes,
    required this.imageWidth,
    required this.imageHeight,
    required this.color,
  });

  final List<OcrBox> boxes;
  final double imageWidth;
  final double imageHeight;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / imageWidth;
    final sy = size.height / imageHeight;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color;
    for (final b in boxes) {
      canvas.drawRect(
        Rect.fromLTRB(b.left * sx, b.top * sy, b.right * sx, b.bottom * sy),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BoxPainter old) =>
      old.boxes != boxes || old.color != color;
}
