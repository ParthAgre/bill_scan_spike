// Dart (dart:io, no Flutter). Reads a test-set folder:
//
//   <set>/bill07.json        the ground truth (label)
//   <set>/bill07.jpg         a photo of that bill ("photo")
//   <set>/bill07.scan.jpg    the same bill through the document scanner ("scan")
//   <set>/ocr/<image>.json   OCR results the app saved on its last run
//
// Every image whose name starts with "<label id>." belongs to that label, so
// one label can serve a photo and a scan. Files ending .draft.json are drafts
// waiting for the owner's check and are not used.
import 'dart:convert';
import 'dart:io';

import 'ground_truth.dart';

const imageExtensions = {'.jpg', '.jpeg', '.png', '.webp'};

class SetEntry {
  const SetEntry(this.truth, this.image);
  final GroundTruth truth;
  final File image;

  String get imageName => image.uri.pathSegments.last;

  /// The image name without extension: the OCR file's name.
  String get imageBase {
    final n = imageName;
    return n.substring(0, n.lastIndexOf('.'));
  }

  String get source =>
      imageName.toLowerCase().contains('.scan.') ? 'scan' : 'photo';
}

class TestSet {
  TestSet(this.name, this.dir, this.entries, this.unlabelled, this.unused);

  final String name;
  final Directory dir;
  final List<SetEntry> entries;

  /// Images with no label: not scored.
  final List<String> unlabelled;

  /// Labels with no image, and labels that couldn't be read (with why).
  final List<String> unused;

  Directory get ocrDir => Directory('${dir.path}/ocr');
}

String _ext(String name) {
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot).toLowerCase();
}

TestSet readTestSet(String name, Directory dir) {
  final files = dir.existsSync()
      ? (dir.listSync().whereType<File>().toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
      : <File>[];
  final images = [
    for (final f in files)
      if (imageExtensions.contains(_ext(f.uri.pathSegments.last))) f,
  ];
  final usedImages = <File>{};
  final entries = <SetEntry>[];
  final unused = <String>[];
  for (final f in files) {
    final fileName = f.uri.pathSegments.last;
    if (!fileName.endsWith('.json') || fileName.endsWith('.draft.json')) {
      continue;
    }
    final id = fileName.substring(0, fileName.length - 5);
    GroundTruth truth;
    try {
      truth = GroundTruth.fromJson(
        id,
        jsonDecode(f.readAsStringSync()) as Map<String, dynamic>,
      );
    } catch (e) {
      unused.add('$fileName: $e');
      continue;
    }
    final mine = [
      for (final img in images)
        if (img.uri.pathSegments.last.startsWith('$id.')) img,
    ];
    if (mine.isEmpty) unused.add('$fileName: no image named $id.jpg');
    for (final img in mine) {
      usedImages.add(img);
      entries.add(SetEntry(truth, img));
    }
  }
  return TestSet(name, dir, entries, [
    for (final img in images)
      if (!usedImages.contains(img)) img.uri.pathSegments.last,
  ], unused);
}
