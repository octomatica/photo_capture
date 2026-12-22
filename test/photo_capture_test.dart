import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_capture/photo_capture.dart';

class _FakeCamera implements CameraGateway {
  Object? openError;
  int openCount = 0;

  @override
  Future<CameraZoomRange> open({required CameraFlash flash}) async {
    openCount++;
    if (openError case final error?) throw error;
    return (min: 1.0, max: 4.0);
  }

  @override
  CameraZoomRange get lensZoomRange => (min: 1.0, max: 4.0);

  @override
  Future<void> switchLens(double level) async {}

  @override
  Future<void> close() async {}

  @override
  Future<String> takePicture() async => '/cache/raw.jpg';

  @override
  Future<void> setFlash(CameraFlash flash) async {}

  @override
  Future<void> setZoom(double level) async {}

  @override
  Future<void> focusAt(Offset point) async {}

  @override
  Widget buildPreview() => const SizedBox();
}

class _FakeOrientationTracker implements DeviceOrientationTracker {
  @override
  Stream<CaptureOrientation> watch() => const Stream.empty();
}

class _FakeProcessing implements PhotoProcessingService {
  final processed = <String>[];
  PhotoSizeLimit? limit;
  int? quality;
  Set<String> failing = {};

  @override
  Future<String> process(
    String path, {
    required CaptureOrientation orientation,
    required PhotoSizeLimit limit,
    required int quality,
    DateTime? capturedAt,
  }) async {
    this.limit = limit;
    this.quality = quality;
    if (failing.contains(path)) throw const FormatException('Not a JPEG');
    processed.add(path);
    return path;
  }
}

typedef _PickRequest = ({double maxWidth, double maxHeight, int imageQuality});

void main() {
  late _FakeCamera camera;
  late _FakeProcessing processing;
  late List<String> picked;
  _PickRequest? pickRequest;

  PhotoCapture photoCapture({PhotoCaptureStrings Function()? strings}) => PhotoCapture(
    strings: strings,
    processing: processing,
    camera: () => camera,
    orientationTracker: _FakeOrientationTracker.new,
    pickImages: ({required maxWidth, required maxHeight, required imageQuality}) async {
      pickRequest = (maxWidth: maxWidth, maxHeight: maxHeight, imageQuality: imageQuality);
      return picked;
    },
  );

  Future<Future<List<String>>> openCamera(
    WidgetTester tester,
    PhotoCapture capture, {
    int minCount = 0,
    int? maxCount,
    ValueChanged<String>? onPhotoCaptured,
  }) async {
    late Future<List<String>> result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => result = capture.takePhotos(
              context,
              minCount: minCount,
              maxCount: maxCount,
              onPhotoCaptured: onPhotoCaptured,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return result;
  }

  setUp(() {
    camera = _FakeCamera();
    processing = _FakeProcessing();
    picked = [];
    pickRequest = null;
  });

  group('pickFromGallery', () {
    const settings = PhotoCaptureSettings(
      sizeLimit: PhotoSizeLimit(longSide: 1600, shortSide: 1200),
      quality: 70,
    );

    test('asks the picker for a square box of the long side at the settings quality', () async {
      // Act
      await photoCapture().pickFromGallery(settings: settings);

      // Assert
      expect(pickRequest, (maxWidth: 1600.0, maxHeight: 1600.0, imageQuality: 70));
    });

    test('processes every picked photo with the settings', () async {
      // Arrange
      picked = ['/picked/a.jpg', '/picked/b.jpg'];

      // Act
      final photos = await photoCapture().pickFromGallery(settings: settings);

      // Assert
      expect(photos, ['/picked/a.jpg', '/picked/b.jpg']);
      expect(processing.processed, ['/picked/a.jpg', '/picked/b.jpg']);
      expect(processing.limit, settings.sizeLimit);
      expect(processing.quality, 70);
    });

    test('keeps a photo that cannot be processed as the picker returned it', () async {
      // Arrange
      picked = ['/picked/a.png'];
      processing.failing = {'/picked/a.png'};

      // Act
      final photos = await photoCapture().pickFromGallery();

      // Assert
      expect(photos, ['/picked/a.png']);
    });
  });

  group('takePhotos', () {
    testWidgets('opens the camera with the texts the host app gives', (tester) async {
      // Arrange
      final capture = photoCapture(
        strings: () => const PhotoCaptureStrings(done: 'Готово', takePhoto: 'Снять'),
      );

      // Act
      await openCamera(tester, capture);

      // Assert
      expect(find.text('Готово'), findsOneWidget);
      expect(find.bySemanticsLabel('Снять'), findsOneWidget);
    });

    testWidgets('returns no photos when closed without taking any', (tester) async {
      // Arrange
      final result = await openCamera(tester, photoCapture());

      // Act
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      // Assert
      expect(await result, isEmpty);
    });

    testWidgets('returns the photos taken, processed', (tester) async {
      // Arrange
      final result = await openCamera(tester, photoCapture(), minCount: 2);

      // Act
      await tester.tap(find.bySemanticsLabel('Take photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Done'));
      await tester.pumpAndSettle();

      // Assert
      expect(await result, ['/cache/raw.jpg']);
      expect(processing.processed, ['/cache/raw.jpg']);
      expect(processing.quality, PhotoCaptureSettings.defaultQuality);
    });
  });

  testWidgets('reports the frame path at the shutter, before processing', (tester) async {
    // Arrange
    final captured = <({String path, List<String> processed})>[];
    final result = await openCamera(
      tester,
      photoCapture(),
      maxCount: 1,
      onPhotoCaptured: (path) => captured.add((path: path, processed: [...processing.processed])),
    );

    // Act
    await tester.tap(find.bySemanticsLabel('Take photo'));
    await tester.pumpAndSettle();

    // Assert
    expect(await result, ['/cache/raw.jpg']);
    expect(captured.single.path, '/cache/raw.jpg');
    expect(captured.single.processed, isEmpty);
  });

  testWidgets('closes by itself once maxCount photos are taken', (tester) async {
    // Arrange
    final result = await openCamera(tester, photoCapture(), maxCount: 1);

    // Act
    await tester.tap(find.bySemanticsLabel('Take photo'));
    await tester.pumpAndSettle();

    // Assert
    expect(await result, ['/cache/raw.jpg']);
    expect(find.bySemanticsLabel('Take photo'), findsNothing);
  });

  group('camera messages', () {
    testWidgets('tells the user to allow the camera in settings when access is denied', (
      tester,
    ) async {
      // Arrange
      camera.openError = const CameraAccessDeniedException();

      // Act
      await openCamera(tester, photoCapture());

      // Assert
      expect(find.text(const PhotoCaptureStrings().permissionDenied), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
    });

    testWidgets('offers a retry when the camera fails to start', (tester) async {
      // Arrange
      camera.openError = StateError('busy');
      await openCamera(tester, photoCapture());
      camera.openError = null;

      // Act
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      // Assert
      expect(camera.openCount, 2);
      expect(find.text('Retry'), findsNothing);
    });
  });

  group('PhotoCaptureStrings.of', () {
    testWidgets('falls back to English without a scope', (tester) async {
      // Arrange
      late PhotoCaptureStrings strings;
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            strings = PhotoCaptureStrings.of(context);
            return const SizedBox();
          },
        ),
      );

      // Assert
      expect(strings.done, 'Done');
    });

    testWidgets('reads the nearest scope', (tester) async {
      // Arrange
      late PhotoCaptureStrings strings;
      await tester.pumpWidget(
        PhotoCaptureStringsScope(
          strings: const PhotoCaptureStrings(retry: 'Повторить'),
          child: Builder(
            builder: (context) {
              strings = PhotoCaptureStrings.of(context);
              return const SizedBox();
            },
          ),
        ),
      );

      // Assert
      expect(strings.retry, 'Повторить');
    });
  });
}
