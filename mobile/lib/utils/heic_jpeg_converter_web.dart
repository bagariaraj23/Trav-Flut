import 'dart:async';
import 'dart:js_interop';

import 'package:image_picker/image_picker.dart';
import 'package:tripthread/utils/media_formats.dart';
import 'package:web/web.dart' as web;

Future<XFile?> convertHeicFileToJpeg(
  XFile file, {
  double quality = 0.85,
}) async {
  final image = web.HTMLImageElement();
  final loaded = Completer<void>();
  image.onLoad.listen((_) {
    if (!loaded.isCompleted) loaded.complete();
  });
  image.onError.listen((_) {
    if (!loaded.isCompleted) {
      loaded.completeError(Exception('Could not decode the selected photo.'));
    }
  });
  image.src = file.path;
  await loaded.future.timeout(const Duration(seconds: 20));

  final sourceWidth = image.naturalWidth;
  final sourceHeight = image.naturalHeight;
  if (sourceWidth <= 0 || sourceHeight <= 0) {
    return null;
  }

  const maxSide = 1920;
  final longest = sourceWidth > sourceHeight ? sourceWidth : sourceHeight;
  final scale = longest > maxSide ? maxSide / longest : 1.0;
  final targetWidth = (sourceWidth * scale).round().clamp(1, 100000);
  final targetHeight = (sourceHeight * scale).round().clamp(1, 100000);

  final canvas = web.HTMLCanvasElement()
    ..width = targetWidth
    ..height = targetHeight;
  canvas.context2D.drawImage(
    image,
    0,
    0,
    targetWidth.toDouble(),
    targetHeight.toDouble(),
  );

  final blobReady = Completer<web.Blob>();
  canvas.toBlob(
    ((web.Blob? blob) {
      if (blobReady.isCompleted) return;
      if (blob == null) {
        blobReady.completeError(Exception('Could not encode the selected photo.'));
        return;
      }
      blobReady.complete(blob);
    }).toJS,
    'image/jpeg',
    quality.clamp(0.1, 1.0).toDouble().toJS,
  );
  final blob = await blobReady.future.timeout(const Duration(seconds: 20));
  final url = web.URL.createObjectURL(blob);
  final sourceName = file.name.isNotEmpty ? file.name : 'photo.heic';

  return XFile(
    url,
    mimeType: 'image/jpeg',
    name: jpegFilenameFor(sourceName),
    length: blob.size,
  );
}
