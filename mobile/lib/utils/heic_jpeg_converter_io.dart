import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tripthread/utils/media_formats.dart';

const _mediaChannel = MethodChannel('com.tripthrd.media');

Future<XFile?> convertHeicFileToJpeg(
  XFile file, {
  double quality = 0.85,
}) async {
  if (defaultTargetPlatform != TargetPlatform.iOS) {
    return null;
  }

  final convertedPath = await _mediaChannel.invokeMethod<String>(
    'convertHeicToJpeg',
    {
      'path': file.path,
      'quality': quality,
    },
  );
  if (convertedPath == null || convertedPath.isEmpty) {
    return null;
  }

  return XFile(
    convertedPath,
    mimeType: 'image/jpeg',
    name: jpegFilenameFor(
      file.name.isNotEmpty ? file.name : 'photo.heic',
    ),
  );
}
