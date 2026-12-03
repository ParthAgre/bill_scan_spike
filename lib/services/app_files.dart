import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// The app's own folder on shared storage:
/// /sdcard/Android/data/com.fyntrest.bill_scan_spike/files/
/// adb can push and pull here; the app needs no storage permission.
class AppFiles {
  static Future<Directory> root() async {
    final dir =
        await getExternalStorageDirectory() ??
        await getApplicationDocumentsDirectory();
    return dir;
  }

  static Future<Directory> sub(String name) async {
    final dir = Directory('${(await root()).path}/$name');
    await dir.create(recursive: true);
    return dir;
  }

  static String stamp(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}${two(t.month)}${two(t.day)}_'
        '${two(t.hour)}${two(t.minute)}${two(t.second)}';
  }

  /// Appends one recognition to timings.csv (for the speed report).
  static Future<void> logTiming({
    required String source,
    required int ms,
    required int callNumber,
    required int lines,
    int? width,
    int? height,
    int? modelWaitMs,
  }) async {
    final file = File('${(await root()).path}/timings.csv');
    if (!await file.exists()) {
      await file.writeAsString(
        'time,source,call,cold_or_warm,ms,lines,width,height,model_wait_ms\n',
      );
    }
    final kind = callNumber == 1 ? 'cold' : 'warm';
    await file.writeAsString(
      '${DateTime.now().toIso8601String()},$source,$callNumber,$kind,$ms,'
      '$lines,${width ?? ''},${height ?? ''},${modelWaitMs ?? ''}\n',
      mode: FileMode.append,
    );
  }
}
