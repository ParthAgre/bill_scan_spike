import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../eval/report.dart';
import '../eval/score.dart';
import '../eval/test_set.dart';
import '../parser/bill_parser.dart';
import '../services/app_files.dart';
import '../services/image_size.dart';
import '../services/ocr_service.dart';
import 'parsed_view.dart';

/// Phase 3: reads every labelled bill in the chosen sets (folders under the
/// app's sets/), compares the parser's result with the label and writes the
/// accuracy report.
class TestRunScreen extends StatefulWidget {
  const TestRunScreen({super.key});

  @override
  State<TestRunScreen> createState() => _TestRunScreenState();
}

class _TestRunScreenState extends State<TestRunScreen> {
  List<TestSet> _sets = [];
  final Set<String> _chosen = {};
  String? _root;
  String? _progress;
  String? _report;
  String? _verdict;
  String? _savedAs;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final root = await AppFiles.sub('sets');
    final dirs = root.listSync().whereType<Directory>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    final sets = [
      for (final d in dirs)
        readTestSet(d.uri.pathSegments.lastWhere((s) => s.isNotEmpty), d),
    ];
    setState(() {
      _root = root.path;
      _sets = sets;
      _chosen
        ..clear()
        ..addAll([
          for (final s in sets)
            if (s.entries.isNotEmpty) s.name,
        ]);
    });
  }

  Future<void> _runAll() async {
    setState(() {
      _running = true;
      _report = null;
      _verdict = null;
      _savedAs = null;
    });
    final started = DateTime.now();
    final summaries = <SetSummary>[];
    for (final set in _sets.where((s) => _chosen.contains(s.name))) {
      await set.ocrDir.create(recursive: true);
      final scores = <BillScore>[];
      for (var i = 0; i < set.entries.length; i++) {
        final e = set.entries[i];
        setState(
          () => _progress =
              'Set ${set.name}: ${i + 1} / ${set.entries.length} · ${e.imageName}',
        );
        try {
          final size = await displayedImageSize(e.image.path);
          var ocr = await OcrService.instance.recognize(
            e.image.path,
            source: e.source,
          );
          if (size != null) ocr = ocr.withImageSize(size.$1, size.$2);
          await File(
            '${set.ocrDir.path}/${e.imageBase}.json',
          ).writeAsString(jsonEncode(ocr.toJson()));
          scores.add(
            scoreBill(
              parseBill(billLinesOf(ocr)),
              e.truth,
              image: e.imageName,
              source: e.source,
              ms: ocr.recognitionMs,
            ),
          );
        } catch (err) {
          scores.add(
            BillScore.failed(
              e.truth,
              image: e.imageName,
              source: e.source,
              error: '$err',
            ),
          );
        }
      }
      summaries.add(SetSummary(set.name, scores));
    }
    final took = DateTime.now().difference(started);
    final notes = [
      for (final s in _sets.where((s) => _chosen.contains(s.name))) ...[
        if (s.unlabelled.isNotEmpty)
          'Set ${s.name}: ${s.unlabelled.length} image(s) without a label, '
              'not scored: ${s.unlabelled.join(', ')}',
        for (final u in s.unused) 'Set ${s.name}: label not used: $u',
      ],
    ];
    final md = reportMarkdown(
      summaries,
      about: [
        'Run on the device: $started, ${took.inSeconds} s in all',
        'Android: ${Platform.operatingSystemVersion}',
        'The first bill of the run may be a cold start (model load)',
        ...notes,
      ],
    );
    final reports = await AppFiles.sub('reports');
    final name = 'report_${AppFiles.stamp(started)}.md';
    await File('${reports.path}/$name').writeAsString(md);
    if (!mounted) return;
    setState(() {
      _running = false;
      _progress = null;
      _report = md;
      _verdict = verdictFor(
        summaries.where((s) => s.name == 'A').firstOrNull,
      ).text;
      _savedAs = 'reports/$name';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ready = _sets.any(
      (s) => _chosen.contains(s.name) && s.entries.isNotEmpty,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Test sets')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Sets are the folders in ${_root ?? '…'}. A is your own '
            'bills (it decides the result), B the Hugging Face sample.',
          ),
          const SizedBox(height: 8),
          if (_sets.isEmpty) const Text('No sets yet: see docs/SOP.md §5–6.'),
          for (final s in _sets)
            CheckboxListTile(
              value: _chosen.contains(s.name),
              onChanged: _running || s.entries.isEmpty
                  ? null
                  : (v) => setState(
                      () => v! ? _chosen.add(s.name) : _chosen.remove(s.name),
                    ),
              title: Text('Set ${s.name}'),
              subtitle: Text(
                '${s.entries.length} labelled image(s)'
                '${s.unlabelled.isEmpty ? '' : ' · ${s.unlabelled.length} without a label'}'
                '${s.unused.isEmpty ? '' : ' · ${s.unused.length} label(s) not used'}',
              ),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _running || !ready ? null : _runAll,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Run all'),
          ),
          if (_progress != null) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
            const SizedBox(height: 4),
            Text(_progress!),
          ],
          if (_report != null) ...[
            const SizedBox(height: 16),
            Card(
              color: theme.colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_verdict!, style: theme.textTheme.titleMedium),
              ),
            ),
            Row(
              children: [
                Expanded(child: Text('Saved as $_savedAs')),
                TextButton.icon(
                  icon: const Icon(Icons.copy),
                  label: const Text('Copy'),
                  onPressed: () =>
                      Clipboard.setData(ClipboardData(text: _report!)),
                ),
              ],
            ),
            SelectableText(
              _report!,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}
