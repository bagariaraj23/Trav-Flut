import 'package:flutter_test/flutter_test.dart';
import 'package:tripthread/utils/media_formats.dart';
import 'package:tripthread/utils/validators.dart';

void main() {
  test('accepts iOS photo and video extensions', () {
    expect(Validators.validateFile('IMG_1234.HEIC', 1200), isNull);
    expect(Validators.validateFile('live.heif', 1200), isNull);
    expect(Validators.validateFile('clip.MOV', 1200), isNull);
    expect(Validators.validateFile('clip.m4v', 1200), isNull);
  });

  test('detects HEIC headers used by iPhone photos', () {
    final header = <int>[
      0x00, 0x00, 0x00, 0x18,
      ...'ftyp'.codeUnits,
      ...'heic'.codeUnits,
    ];
    expect(isHeicLikeHeader(header), isTrue);
    expect(looksLikeHeic(filename: 'photo.jpg', headerBytes: header), isTrue);
  });

  test('sanitizes iOS filenames for upload', () {
    expect(sanitizeUploadFilename('Screen Recording.MOV'), 'Screen_Recording.mov');
    expect(jpegFilenameFor('IMG_1234.HEIC'), 'IMG_1234.jpg');
  });

  test('allows browser picks that arrive without an extension', () {
    expect(Validators.validateFile('image', 1200), isNull);
    expect(isBrowserBlobPath('blob:https://app.tripthrd.com/abc'), isTrue);
    expect(mimeTypeForFilename('IMG_1234.HEIC'), 'image/heic');
  });
}
