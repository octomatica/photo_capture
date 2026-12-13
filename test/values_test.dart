import 'package:flutter_test/flutter_test.dart';
import 'package:photo_capture/photo_capture.dart';

void main() {
  test('PhotoSizeLimit.fromSides takes the sides in any order', () {
    // Act
    final limit = PhotoSizeLimit.fromSides(1080, 1920.4);

    // Assert
    expect(limit, const PhotoSizeLimit(longSide: 1920, shortSide: 1080));
  });

  test('PhotoCaptureSettings defaults to 1920×1080 at quality 60', () {
    // Act
    const settings = PhotoCaptureSettings();

    // Assert
    expect(
      settings,
      const PhotoCaptureSettings(
        sizeLimit: PhotoSizeLimit(longSide: 1920, shortSide: 1080),
        quality: 60,
      ),
    );
  });

  test('CameraAccessDeniedException describes itself', () {
    expect(const CameraAccessDeniedException().toString(), 'CameraAccessDeniedException()');
  });
}
