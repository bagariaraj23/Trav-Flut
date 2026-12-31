import 'package:flutter_test/flutter_test.dart';
import 'package:tripthread/utils/cloudinary_utils.dart';

void main() {
  test('image delivery keeps the original Cloudinary URL', () {
    const url =
        'https://res.cloudinary.com/demo/image/upload/v1/tripthread_uploads/user/photo.jpg';

    expect(buildOptimizedImageUrl(url, width: 480, height: 480), url);
  });

  test('non-Cloudinary image URLs stay unchanged', () {
    const url = 'https://lh3.googleusercontent.com/a/example=s96-c';

    expect(buildOptimizedImageUrl(url, width: 96), url);
  });

  test('video delivery keeps the original Cloudinary URL', () {
    const url =
        'https://res.cloudinary.com/demo/video/upload/v1/tripthread_uploads/user/clip.mp4';

    expect(buildOptimizedVideoUrl(url, maxWidth: 800), url);
    expect(buildVideoThumbnailUrl(url, maxWidth: 480), url);
  });
}
