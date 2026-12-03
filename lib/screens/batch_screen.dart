import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../services/app_files.dart';
import '../services/image_size.dart';
import '../services/ocr_service.dart';

/// Reads every image in the app's inbox/ folder (pushed with adb) and saves
/// each OCR result as `fixtures/NAME.json`, for the parser's tests.
class BatchScreen extends StatefulWidget {
  const BatchScreen({super.key});

  @override
  State<BatchScreen> createState() => _BatchScreenState();
}

class _BatchRow {
  _BatchRow(this.name);
  final String name;
  String status = 'waiting';
}

class _BatchScreenState extends State<BatchScreen> {
  static const _imageExtensions = {'.jpg', '.jpeg', '.png', '.webp'};

  final List<_BatchRow> _rows = [];
  String? _folder;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _list();
  }

  Future<List<File>> _images() async {
    final inbox = await AppFiles.sub('inbox');
    _folder = inbox.path;
    final files =
        inbox
            .listSync()
            .whereType<File>()
            .where((f) => _imageExtensions.contains(_ext(f.path)))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    return files;
  }

  static String _ext(String path) {
    final dot = path.lastIndexOf('.');
    return dot < 0 ? '' : path.substring(dot).toLowerCase();
  }

  static String _base(String path) {
    final name = path.split(Platform.pathSeparator).last;
    final dot = name.lastIndexOf('.');
    return dot < 0 ? name : name.substring(0, dot);
  }

  Future<void> _list() async {
    final files = await _images();
    setState(() {
      _rows
        ..clear()
        ..addAll([for (final f in files) _BatchRow(_base(f.path))]);
    });
  }

  Future<void> _runAll() async {
    setState(() => _running = true);
    final files = await _images();
    final fixtures = await AppFiles.sub('fixtures');
    for (var i = 0; i < files.length; i++) {
      final file = files[i];
      final row = _rows.firstWhere((r) => r.name == _base(file.path));
      setState(() => row.status = 'reading…');
      try {
        // A name containing "scan" counts as a scanner image; else raw.
        final source = row.name.toLowerCase().contains('scan') ? 'scan' : 'raw';
        final size = await displayedImageSize(file.path);
        var result = await OcrService.instance.recognize(
          file.path,
          source: source,
        );
        if (size != null) result = result.withImageSize(size.$1, size.$2);
        await File('${fixtures.path}/${row.name}.json').writeAsString(
          const JsonEncoder.withIndent('  ').convert(result.toJson()),
        );
        await AppFiles.logTiming(
          source: source,
          ms: result.recognitionMs,
          callNumber: OcrService.instance.calls,
          lines: result.lines.length,
          width: result.imageWidth,
          height: result.imageHeight,
        );
        setState(
          () => row.status =
              '${result.lines.length} lines · ${result.recognitionMs} ms',
        );
      } catch (e) {
        setState(() => row.status = 'failed: $e');
      }
    }
    if (mounted) setState(() => _running = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Read inbox folder')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Images in: ${_folder ?? '…'}\n'
            'Results go to fixtures/<name>.json in the same app folder.',
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _running || _rows.isEmpty ? null : _runAll,
            child: Text(
              _rows.isEmpty ? 'No images in inbox' : 'Read all ${_rows.length}',
            ),
          ),
          const SizedBox(height: 12),
          for (final r in _rows)
            ListTile(
              dense: true,
              title: Text(r.name),
              subtitle: Text(r.status),
            ),
        ],
      ),
    );
  }
}
