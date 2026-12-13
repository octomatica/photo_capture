import 'package:photo_capture/src/capture_orientation.dart';
import 'package:photo_capture/src/photo_size_limit.dart';
import 'package:photo_capture/src/photo_capture_settings.dart';
import 'package:photo_capture/src/processing/photo_processing_service.dart';
import 'package:photo_capture/src/processing/process_captured_photo.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePhotoProcessingService implements PhotoProcessingService {
  Object? error;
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
  late ProcessCapturedPhotoUseCase useCase;
  final capturedAt = DateTime(2026, 12, 1, 16, 46);

  setUp(() {
    service = _FakePhotoProcessingService();
    useCase = ProcessCapturedPhotoUseCase(service);
  });

  test('processes with the default size and quality when no settings are given', () async {
    // Act
    final result = await useCase(
      path: '/photos/a.jpg',
      orientation: CaptureOrientation.landscapeTopRight,
      capturedAt: capturedAt,
    );

    // Assert
    expect(result.getOrNull(), '/photos/a.jpg');
    expect(service.limit, const PhotoSizeLimit(longSide: 1920, shortSide: 1080));
    expect(service.quality, 60);
    expect(service.orientation, CaptureOrientation.landscapeTopRight);
    expect(service.capturedAt, capturedAt);
  });

  test('uses the size limit and quality of the settings', () async {
    // Act
    await useCase(
      path: '/photos/a.jpg',
      orientation: CaptureOrientation.portrait,
      capturedAt: capturedAt,
      settings: const PhotoCaptureSettings(
        sizeLimit: PhotoSizeLimit(longSide: 1280, shortSide: 800),
        quality: 80,
      ),
    );

    // Assert
    expect(service.limit, const PhotoSizeLimit(longSide: 1280, shortSide: 800));
    expect(service.quality, 80);
  });

  test('returns the processing error as a failure', () async {
    // Arrange
    service.error = const FormatException('broken');

    // Act
    final result = await useCase(
      path: '/photos/a.jpg',
      orientation: CaptureOrientation.portrait,
      capturedAt: capturedAt,
    );

    // Assert
    expect(result.exceptionOrNull(), isA<FormatException>());
  });
}
