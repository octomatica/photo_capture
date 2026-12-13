import 'dart:io';

import 'package:photo_capture/src/processing/photo_resizer.dart';
import 'package:photo_capture/src/processing/photo_processing_service_impl.dart';
import 'package:photo_capture/src/capture_orientation.dart';
import 'package:photo_capture/src/photo_size_limit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

const _dateTimeOriginalTag = 0x9003;
const _limit = PhotoSizeLimit(longSide: 1920, shortSide: 1080);
final _capturedAt = DateTime(2026, 12, 1, 16, 46, 12);

void main() {
  late Directory root;
  late PhotoProcessingServiceImpl service;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('photo_processing_test');
    service = PhotoProcessingServiceImpl(_FakeResizer(isResized: false));
  });

  tearDown(() => root.delete(recursive: true));

  /// Writes a portrait frame as the camera delivers it: red top half, blue bottom half.
  Future<String> writeFrame({
    int width = 40,
    int height = 80,
    int? exifOrientation,
    String? exifDate,
  }) async {
    final frame = img.Image(width: width, height: height);
    img.fillRect(frame, x1: 0, y1: 0, x2: width, y2: height ~/ 2, color: img.ColorRgb8(255, 0, 0));
    img.fillRect(
      frame,
      x1: 0,
      y1: height ~/ 2,
      x2: width,
      y2: height,
      color: img.ColorRgb8(0, 0, 255),
    );
    if (exifOrientation != null) frame.exif.imageIfd.orientation = exifOrientation;
    if (exifDate != null) frame.exif.exifIfd[_dateTimeOriginalTag] = exifDate;
    final path = p.join(root.path, 'frame_${DateTime.now().microsecondsSinceEpoch}.jpg');
    await File(path).writeAsBytes(img.encodeJpg(frame, quality: 95));
    return path;
  }

  Future<img.Image> readPhoto(String path) async => img.decodeJpg(await File(path).readAsBytes())!;

  bool isRed(img.Pixel pixel) => pixel.r > 200 && pixel.b < 60;

  Future<img.Image> processFrame(CaptureOrientation orientation) async {
    final path = await writeFrame();
    await service.process(
      path,
      orientation: orientation,
      limit: _limit,
      quality: 90,
      capturedAt: _capturedAt,
    );
    return readPhoto(path);
  }

  group('orientation', () {
    test('keeps a portrait frame as it is', () async {
      // Act
      final photo = await processFrame(CaptureOrientation.portrait);

      // Assert
      expect((photo.width, photo.height), (40, 80));
      expect(isRed(photo.getPixel(20, 10)), isTrue);
    });

    test(
      'turns a frame shot with the top edge left into landscape, frame top on the left',
      () async {
        // Act
        final photo = await processFrame(CaptureOrientation.landscapeTopLeft);

        // Assert
        expect((photo.width, photo.height), (80, 40));
        expect(isRed(photo.getPixel(10, 20)), isTrue);
        expect(isRed(photo.getPixel(70, 20)), isFalse);
      },
    );

    test(
      'turns a frame shot with the top edge right into landscape, frame top on the right',
      () async {
        // Act
        final photo = await processFrame(CaptureOrientation.landscapeTopRight);

        // Assert
        expect((photo.width, photo.height), (80, 40));
        expect(isRed(photo.getPixel(70, 20)), isTrue);
        expect(isRed(photo.getPixel(10, 20)), isFalse);
      },
    );

    test('flips a frame shot upside down', () async {
      // Act
      final photo = await processFrame(CaptureOrientation.portraitUpsideDown);

      // Assert
      expect((photo.width, photo.height), (40, 80));
      expect(isRed(photo.getPixel(20, 70)), isTrue);
    });

    test('bakes an EXIF orientation into pixels and drops the tag', () async {
      // Arrange: orientation 6 means "rotate 90° clockwise to display".
      final path = await writeFrame(exifOrientation: 6);

      // Act
      await service.process(
        path,
        orientation: CaptureOrientation.portrait,
        limit: _limit,
        quality: 90,
        capturedAt: _capturedAt,
      );

      // Assert
      final photo = await readPhoto(path);
      expect((photo.width, photo.height), (80, 40));
      expect(photo.exif.imageIfd.hasOrientation, isFalse);
    });
  });

  group('size', () {
    Future<img.Image> processSized(int width, int height) async {
      final path = await writeFrame(width: width, height: height);
      await service.process(
        path,
        orientation: CaptureOrientation.portrait,
        limit: const PhotoSizeLimit(longSide: 200, shortSide: 100),
        quality: 90,
        capturedAt: _capturedAt,
      );
      return readPhoto(path);
    }

    test(
      'fits a portrait photo by its long side instead of squeezing it to the short one',
      () async {
        // Act
        final photo = await processSized(400, 800);

        // Assert
        expect((photo.width, photo.height), (100, 200));
      },
    );

    test('fits a landscape photo by its long side', () async {
      // Act
      final photo = await processSized(800, 400);

      // Assert
      expect((photo.width, photo.height), (200, 100));
    });

    test('never enlarges a photo smaller than the limit', () async {
      // Act
      final photo = await processSized(50, 80);

      // Assert
      expect((photo.width, photo.height), (50, 80));
    });
  });

  group('EXIF capture date', () {
    Future<String?> processedDate({String? exifDate}) async {
      final path = await writeFrame(exifDate: exifDate);
      await service.process(
        path,
        orientation: CaptureOrientation.landscapeTopLeft,
        limit: const PhotoSizeLimit(longSide: 60, shortSide: 30),
        quality: 90,
        capturedAt: _capturedAt,
      );
      final photo = await readPhoto(path);
      return photo.exif.exifIfd[_dateTimeOriginalTag]?.toString();
    }

    test('keeps the date the camera wrote through rotation and resizing', () async {
      // Act
      final date = await processedDate(exifDate: '2025:01:02 03:04:05');

      // Assert
      expect(date, '2025:01:02 03:04:05');
    });

    test('stamps the capture time when the camera wrote no date', () async {
      // Act
      final date = await processedDate();

      // Assert
      expect(date, '2026:12:01 16:46:12');
    });

    test('leaves a photo without a date undated when no capture time is given', () async {
      // Arrange
      final path = await writeFrame();

      // Act
      await service.process(
        path,
        orientation: CaptureOrientation.portrait,
        limit: _limit,
        quality: 90,
      );

      // Assert
      final photo = await readPhoto(path);
      expect(photo.exif.exifIfd.containsKey(_dateTimeOriginalTag), isFalse);
    });

    test('keeps the date of a photo when no capture time is given', () async {
      // Arrange
      final path = await writeFrame(exifDate: '2025:01:02 03:04:05');

      // Act
      await service.process(
        path,
        orientation: CaptureOrientation.portrait,
        limit: _limit,
        quality: 90,
      );

      // Assert
      final photo = await readPhoto(path);
      expect(photo.exif.exifIfd[_dateTimeOriginalTag]?.toString(), '2025:01:02 03:04:05');
    });
  });

  test('fails on a file that is not a JPEG and leaves it untouched', () async {
    // Arrange
    final path = p.join(root.path, 'broken.jpg');
    await File(path).writeAsString('not a photo');

    // Act
    final process = service.process(
      path,
      orientation: CaptureOrientation.portrait,
      limit: _limit,
      quality: 90,
      capturedAt: _capturedAt,
    );

    // Assert
    await expectLater(process, throwsException);
    expect(await File(path).readAsString(), 'not a photo');
  });

  group('photo resized by the platform codec', () {
    late _FakeResizer resizer;

    setUp(() {
      resizer = _FakeResizer(isResized: true);
      service = PhotoProcessingServiceImpl(resizer);
    });

    test('asks the codec to turn, fit and encode the photo', () async {
      // Arrange
      final path = await writeFrame(exifDate: '2026:12:01 10:00:00');

      // Act
      await service.process(
        path,
        orientation: CaptureOrientation.landscapeTopRight,
        limit: _limit,
        quality: 60,
      );

      // Assert
      expect(resizer.calls, [(path: path, limit: _limit, clockwiseDegrees: 90, quality: 60)]);
    });

    test('keeps a dated photo exactly as the codec wrote it', () async {
      // Arrange
      final path = await writeFrame(exifDate: '2026:12:01 10:00:00');
      final resized = await File(path).readAsBytes();

      // Act
      await service.process(
        path,
        orientation: CaptureOrientation.landscapeTopRight,
        limit: _limit,
        quality: 60,
        capturedAt: _capturedAt,
      );

      // Assert
      expect(await File(path).readAsBytes(), resized);
    });

    test('stamps the capture time on an undated photo without re-encoding it', () async {
      // Arrange
      final path = await writeFrame();
      final before = await readPhoto(path);

      // Act
      await service.process(
        path,
        orientation: CaptureOrientation.portrait,
        limit: _limit,
        quality: 60,
        capturedAt: _capturedAt,
      );

      // Assert
      final photo = await readPhoto(path);
      expect(photo.exif.exifIfd[_dateTimeOriginalTag]?.toString(), '2026:12:01 16:46:12');
      expect(photo.getBytes(), before.getBytes());
    });

    test('leaves an undated photo undated when no capture time is given', () async {
      // Arrange
      final path = await writeFrame();
      final resized = await File(path).readAsBytes();

      // Act
      await service.process(
        path,
        orientation: CaptureOrientation.portrait,
        limit: _limit,
        quality: 60,
      );

      // Assert
      expect(await File(path).readAsBytes(), resized);
    });

    test('fits a photo the codec left over the limit, without turning it again', () async {
      // Arrange
      final path = await writeFrame(width: 400, height: 800);

      // Act
      await service.process(
        path,
        orientation: CaptureOrientation.landscapeTopRight,
        limit: const PhotoSizeLimit(longSide: 240, shortSide: 100),
        quality: 90,
      );

      // Assert
      final photo = await readPhoto(path);
      expect((photo.width, photo.height), (100, 200));
      expect(isRed(photo.getPixel(50, 20)), isTrue);
    });

    test('bakes in an EXIF orientation the codec left behind', () async {
      // Arrange
      final path = await writeFrame(exifOrientation: 6);

      // Act
      await service.process(
        path,
        orientation: CaptureOrientation.portrait,
        limit: _limit,
        quality: 90,
      );

      // Assert
      final photo = await readPhoto(path);
      expect((photo.width, photo.height), (80, 40));
      expect(photo.exif.imageIfd.orientation, isNull);
    });
  });
}

typedef _ResizeCall = ({String path, PhotoSizeLimit limit, int clockwiseDegrees, int quality});

/// Stands in for the platform codec; the file is left as the test wrote it.
class _FakeResizer implements PhotoResizer {
  final bool isResized;
  final calls = <_ResizeCall>[];

  _FakeResizer({required this.isResized});

  @override
  Future<bool> resize(
    String path, {
    required PhotoSizeLimit limit,
    required int clockwiseDegrees,
    required int quality,
  }) async {
    calls.add((path: path, limit: limit, clockwiseDegrees: clockwiseDegrees, quality: quality));
    return isResized;
  }
}
