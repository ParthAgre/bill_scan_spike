import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

/// The size of an image file as Flutter displays it (EXIF orientation
/// applied), which is the space ML Kit's boxes are drawn in.
Future<(int, int)?> displayedImageSize(String path) =>
    imageProviderSize(FileImage(File(path)));

Future<(int, int)?> imageProviderSize(ImageProvider image) {
  final completer = Completer<(int, int)?>();
  final stream = image.resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      if (!completer.isCompleted) {
        completer.complete((info.image.width, info.image.height));
      }
      stream.removeListener(listener);
    },
    onError: (_, _) {
      if (!completer.isCompleted) completer.complete(null);
      stream.removeListener(listener);
    },
  );
  stream.addListener(listener);
  return completer.future;
}
