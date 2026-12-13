import 'package:photo_capture/src/capture_orientation.dart';
import 'package:photo_capture/src/photo_size_limit.dart';
import 'package:photo_capture/src/photo_capture_settings.dart';
import 'package:photo_capture/src/processing/photo_processing_service.dart';
import 'package:photo_capture/src/processing/process_picked_photo.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePhotoProcessingService implements PhotoProcessingService {
  Object? error;
  int calls = 0;
  PhotoSizeLimit? limit;
  int? quality;
  CaptureOrientation? orientation;
  DateTime? capturedAt;

  @override
  Future<String> process(
    String path, {
    required CaptureOrientation orientation,
    required PhotoSizeLimit limit,
    required int quality,
    DateTime? capturedAt,
  }) async {
    calls++;
    if (error case final error?) throw error;
    this.orientation = orientation;
    this.limit = limit;
    this.quality = quality;
    this.capturedAt = capturedAt;
    return path;
  }
}

void main() {
  late _FakePhotoProcessingService service;
  late ProcessPickedPhotoUseCase useCase;

  setUp(() {
    service = _FakePhotoProcessingService();
    useCase = ProcessPickedPhotoUseCase(service);
  });

  test('processes with the default size and quality when no settings are given', () async {
    // Act
    final result = await useCase(path: '/photos/a.jpg');

    // Assert
    expect(result.getOrNull(), '/photos/a.jpg');
    expect(service.limit, const PhotoSizeLimit(longSide: 1920, shortSide: 1080));
    expect(service.quality, 60);
  });

  test('only bakes the photo\'s own EXIF orientation, with no extra turn', () async {
    // Act
    await useCase(path: '/photos/a.jpg');

    // Assert
    expect(service.orientation, CaptureOrientation.portrait);
  });

  test('stamps no capture date, so a photo without one gets no watermark time', () async {
    // Act
    await useCase(path: '/photos/a.jpg');

    // Assert
    expect(service.calls, 1);
    expect(service.capturedAt, isNull);
  });

  test('uses the size limit and quality of the settings', () async {
    // Act
    await useCase(
      path: '/photos/a.jpg',
      settings: const PhotoCaptureSettings(
        sizeLimit: PhotoSizeLimit(longSide: 1920, shortSide: 1080),
        quality: 80,
      ),
    );

    // Assert
    expect(service.limit, const PhotoSizeLimit(longSide: 1920, shortSide: 1080));
    expect(service.quality, 80);
  });

  test('fails with the service error', () async {
    // Arrange
    final error = Exception('decode failed');
    service.error = error;

    // Act
    final result = await useCase(path: '/photos/a.jpg');

    // Assert
    expect(result.exceptionOrNull(), error);
  });
}
