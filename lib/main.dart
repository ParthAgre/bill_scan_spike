import 'package:flutter/material.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:image_picker/image_picker.dart';

import 'coined_preview/txn_detail_screen.dart';
import 'screens/batch_screen.dart';
import 'screens/result_screen.dart';
import 'screens/test_run_screen.dart';

void main() {
  runApp(const BillScanSpikeApp());
}

class BillScanSpikeApp extends StatelessWidget {
  const BillScanSpikeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bill scan spike',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _message;
  bool _busy = false;

  Future<void> _scan() async {
    final scanner = DocumentScanner(
      options: DocumentScannerOptions(
        documentFormats: {DocumentFormat.jpeg},
        pageLimit: 1,
        mode: ScannerMode.full,
        isGalleryImport: true,
      ),
    );
    try {
      setState(() => _busy = true);
      final result = await scanner.scanDocument();
      final images = result.images;
      if (images == null || images.isEmpty) {
        setState(() => _message = 'Scanner returned no image.');
        return;
      }
      _open(images.first, 'scan');
    } catch (e) {
      // The scanner throws when the user cancels, too.
      setState(() => _message = 'Scan stopped: $e');
    } finally {
      await scanner.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick() async {
    try {
      setState(() => _busy = true);
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file == null) return;
      _open(file.path, 'raw');
    } catch (e) {
      setState(() => _message = 'Couldn\'t open the photo: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _open(String path, String source) {
    setState(() => _message = null);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ResultScreen(imagePath: path, source: source),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bill scan spike')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilledButton.icon(
            onPressed: _busy ? null : _scan,
            icon: const Icon(Icons.document_scanner),
            label: const Text('Scan bill'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.photo_library),
            label: const Text('Pick from gallery'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const BatchScreen(),
                    ),
                  ),
            icon: const Icon(Icons.folder_open),
            label: const Text('Read inbox folder'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const TestRunScreen(),
                    ),
                  ),
            icon: const Icon(Icons.fact_check),
            label: const Text('Test sets (accuracy)'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const TransactionsScreen(),
                    ),
                  ),
            icon: const Icon(Icons.receipt_long),
            label: const Text('coined. preview: transactions'),
          ),
          const SizedBox(height: 24),
          const Text(
            'Scan bill uses Google\'s document scanner (auto-crop, '
            'flattening, shadow removal). Pick from gallery reads the photo '
            'as it is, for comparison. Nothing leaves the phone.',
          ),
          if (_message != null) ...[
            const SizedBox(height: 16),
            Text(
              _message!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    );
  }
}
