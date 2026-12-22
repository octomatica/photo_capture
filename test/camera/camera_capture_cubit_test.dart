import 'dart:async';
import 'dart:io';

import 'package:photo_capture/src/capture_orientation.dart';
import 'package:photo_capture/src/photo_size_limit.dart';
import 'package:photo_capture/src/orientation/device_orientation_tracker.dart';
import 'package:photo_capture/src/processing/photo_processing_service.dart';
import 'package:photo_capture/src/processing/process_captured_photo.dart';
import 'package:photo_capture/src/camera/camera_access_denied_exception.dart';
import 'package:photo_capture/src/camera/camera_capture_cubit.dart';
import 'package:photo_capture/src/camera/camera_capture_state.dart';
import 'package:photo_capture/src/camera/camera_gateway.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCamera implements CameraGateway {
  int openCount = 0;
  int closeCount = 0;
  Object? openError;
  Object? takePictureError;
  Object? closeError;
  Completer<CameraZoomRange>? pendingOpen;
  Completer<void>? pendingPicture;
  CameraFlash? openedFlash;
  CameraFlash? flash;
  double? zoom;
  Offset? focus;
  CameraZoomRange zoomRange = (min: 1.0, max: 8.0);

  /// A separate ultra-wide lens covering 0.5x up to 1x, as on an iPhone.
  bool hasUltraWide = false;
  bool isOnUltraWide = false;
  final switches = <double>[];
  Completer<void>? pendingSwitch;
  Object? switchError;
  int _pictureCount = 0;

  @override
  Future<CameraZoomRange> open({required CameraFlash flash}) async {
    openCount++;
    openedFlash = flash;
    if (openError case final error?) throw error;
    if (pendingOpen case final pending?) return pending.future;
    isOnUltraWide = false;
    return hasUltraWide ? (min: 0.5, max: zoomRange.max) : zoomRange;
  }

  @override
  CameraZoomRange get lensZoomRange => isOnUltraWide ? (min: 0.5, max: 1.0) : zoomRange;

  @override
  Future<void> switchLens(double level) async {
    switches.add(level);
    if (pendingSwitch case final pending?) await pending.future;
    if (switchError case final error?) throw error;
    isOnUltraWide = level < 1;
    zoom = level;
  }

  @override
  Future<void> close() async {
    closeCount++;
    if (closeError case final error?) throw error;
  }

  @override
  Future<String> takePicture() async {
    if (pendingPicture case final pending?) await pending.future;
    if (takePictureError case final error?) throw error;
    return '/cache/raw_${++_pictureCount}.jpg';
  }

  @override
  Future<void> setFlash(CameraFlash flash) async => this.flash = flash;

  @override
  Future<void> setZoom(double level) async => zoom = level;

  @override
  Future<void> focusAt(Offset point) async => focus = point;

  @override
  Widget buildPreview() => const SizedBox();
}

class _FakeOrientationTracker implements DeviceOrientationTracker {
  final controller = StreamController<CaptureOrientation>.broadcast(sync: true);

  @override
  Stream<CaptureOrientation> watch() => controller.stream;
}

/// Processes photos only when [finish] is called, so tests can look at the in-between state.
class _FakeProcessing implements PhotoProcessingService {
  final requests = <({String path, CaptureOrientation orientation, DateTime? capturedAt})>[];
  final _pending = <Completer<void>>[];
  Object? error;

  @override
  Future<String> process(
    String path, {
    required CaptureOrientation orientation,
    required PhotoSizeLimit limit,
    required int quality,
    DateTime? capturedAt,
  }) async {
    requests.add((path: path, orientation: orientation, capturedAt: capturedAt));
    final completer = Completer<void>();
    _pending.add(completer);
    await completer.future;
    if (error case final error?) throw error;
    return path;
  }

  void finish() {
    for (final completer in _pending) {
      completer.complete();
    }
    _pending.clear();
  }
}

void main() {
  late _FakeCamera camera;
  late _FakeOrientationTracker orientation;
  late _FakeProcessing processing;
  late List<String> deleted;
  late CameraCaptureCubit cubit;
  late List<String> captured;
  final now = DateTime(2026, 12, 1, 17);

  setUp(() {
    camera = _FakeCamera();
    orientation = _FakeOrientationTracker();
    processing = _FakeProcessing();
    deleted = [];
    captured = [];
    cubit = CameraCaptureCubit(
      camera: camera,
      orientationTracker: orientation,
      processPhoto: ProcessCapturedPhotoUseCase(processing),
      deletePhoto: (path) async => deleted.add(path),
      onCaptured: captured.add,
      now: () => now,
    );
  });

  tearDown(() async {
    processing.finish();
    if (!cubit.isClosed) await cubit.close();
  });

  group('open', () {
    test('becomes ready with the camera zoom range', () async {
      // Act
      await cubit.open();

      // Assert
      expect(cubit.state.status, CameraCaptureStatus.ready);
      expect((cubit.state.minZoom, cubit.state.maxZoom, cubit.state.zoom), (1.0, 8.0, 1.0));
    });

    test('starts at 1x when the camera also has an ultra-wide', () async {
      // Arrange
      camera.zoomRange = (min: 0.6, max: 10.0);

      // Act
      await cubit.open();

      // Assert
      expect((cubit.state.minZoom, cubit.state.maxZoom, cubit.state.zoom), (0.6, 10.0, 1.0));
    });

    test('starts at the lowest zoom when the camera cannot go down to 1x', () async {
      // Arrange
      camera.zoomRange = (min: 1.5, max: 4.0);

      // Act
      await cubit.open();

      // Assert
      expect(cubit.state.zoom, 1.5);
    });

    test('joins a start already in progress instead of opening the camera twice', () async {
      // Arrange
      camera.pendingOpen = Completer();

      // Act
      final first = cubit.open();
      final second = cubit.open();
      camera.pendingOpen!.complete((min: 1.0, max: 4.0));
      await Future.wait([first, second]);

      // Assert
      expect(camera.openCount, 1);
      expect(cubit.state.status, CameraCaptureStatus.ready);
    });

    test('reports denied access', () async {
      // Arrange
      camera.openError = const CameraAccessDeniedException();

      // Act
      await cubit.open();

      // Assert
      expect(cubit.state.status, CameraCaptureStatus.accessDenied);
    });

    test('reports a camera that fails to start', () async {
      // Arrange
      camera.openError = StateError('no camera');

      // Act
      await cubit.open();

      // Assert
      expect(cubit.state.status, CameraCaptureStatus.failed);
    });

    test('follows how the phone is held', () async {
      // Arrange
      await cubit.open();

      // Act
      orientation.controller.add(CaptureOrientation.landscapeTopLeft);
      await pumpEventQueue();

      // Assert
      expect(cubit.state.orientation, CaptureOrientation.landscapeTopLeft);
    });
  });

  group('background', () {
    test('releases the camera in the background and reopens it on return', () async {
      // Arrange
      await cubit.open();

      // Act
      await cubit.pause();
      final pausedStatus = cubit.state.status;
      await cubit.resume();

      // Assert
      expect(pausedStatus, CameraCaptureStatus.paused);
      expect(camera.closeCount, 1);
      expect(camera.openCount, 2);
      expect(cubit.state.status, CameraCaptureStatus.ready);
    });

    test('ignores going inactive while the camera starts, as the permission prompt does', () async {
      // Arrange
      camera.pendingOpen = Completer();
      final opening = cubit.open();

      // Act
      await cubit.pause();
      await cubit.resume();
      camera.pendingOpen!.complete((min: 1.0, max: 4.0));
      await opening;

      // Assert
      expect(camera.openCount, 1);
      expect(camera.closeCount, 0);
      expect(cubit.state.status, CameraCaptureStatus.ready);
    });
  });

  group('capture', () {
    test('frees the shutter right away and adds the photo once processed', () async {
      // Arrange
      await cubit.open();
      orientation.controller.add(CaptureOrientation.landscapeTopRight);
      await pumpEventQueue();

      // Act
      await cubit.capture();
      final whileProcessing = cubit.state;
      processing.finish();
      await pumpEventQueue();

      // Assert
      expect(whileProcessing.canCapture, isTrue);
      expect(whileProcessing.processingCount, 1);
      expect(whileProcessing.takenCount, 1);
      expect(cubit.state.photos, ['/cache/raw_1.jpg']);
      expect(cubit.state.processingCount, 0);
      expect(processing.requests.single.orientation, CaptureOrientation.landscapeTopRight);
      expect(processing.requests.single.capturedAt, now);
    });

    test('does nothing before the camera is ready', () async {
      // Act
      await cubit.capture();

      // Assert
      expect(processing.requests, isEmpty);
    });

    test('counts a shutter failure and frees the shutter', () async {
      // Arrange
      await cubit.open();
      camera.takePictureError = StateError('busy');

      // Act
      await cubit.capture();

      // Assert
      expect(cubit.state.failedCaptureCount, 1);
      expect(cubit.state.canCapture, isTrue);
    });

    test('counts a processing failure and drops the photo', () async {
      // Arrange
      await cubit.open();
      processing.error = const FormatException('broken');

      // Act
      await cubit.capture();
      processing.finish();
      await pumpEventQueue();

      // Assert
      expect(cubit.state.failedCaptureCount, 1);
      expect(cubit.state.photos, isEmpty);
      expect(cubit.state.processingCount, 0);
    });

    test('reports the frame path right after the shutter, before processing', () async {
      // Arrange
      await cubit.open();

      // Act
      await cubit.capture();
      await cubit.capture();
      await pumpEventQueue();
      final beforeProcessing = [...captured];
      processing.finish();
      await pumpEventQueue();

      // Assert
      expect(beforeProcessing, ['/cache/raw_1.jpg', '/cache/raw_2.jpg']);
      expect(cubit.state.photos, hasLength(2));
      expect(captured, beforeProcessing);
    });

    test('reports no path when the shutter fails', () async {
      // Arrange
      await cubit.open();
      camera.takePictureError = StateError('busy');

      // Act
      await cubit.capture();

      // Assert
      expect(captured, isEmpty);
    });

    test('keeps taking photos when the capture callback throws', () async {
      // Arrange
      await cubit.close();
      cubit = CameraCaptureCubit(
        camera: camera,
        orientationTracker: orientation,
        processPhoto: ProcessCapturedPhotoUseCase(processing),
        deletePhoto: (path) async => deleted.add(path),
        onCaptured: (_) => throw StateError('host failed'),
        now: () => now,
      );
      await cubit.open();

      // Act
      await cubit.capture();
      processing.finish();
      await pumpEventQueue();

      // Assert
      expect(cubit.state.photos, ['/cache/raw_1.jpg']);
      expect(cubit.state.failedCaptureCount, 0);
    });

    test('deletes a frame that fails to process, with the temporary files next to it', () async {
      // Arrange
      await cubit.open();
      processing.error = const FormatException('broken');

      // Act
      await cubit.capture();
      processing.finish();
      await pumpEventQueue();

      // Assert
      expect(deleted, [
        '/cache/raw_1.jpg',
        '/cache/raw_1.jpg.resized.jpg',
        '/cache/raw_1.jpg.processing',
      ]);
    });

    test('deletes a frame taken while the page is closed without Done', () async {
      // Arrange
      await cubit.open();
      camera.pendingPicture = Completer<void>();
      final capturing = cubit.capture();

      // Act
      final closing = cubit.close();
      camera.pendingPicture!.complete();
      await capturing;
      await closing;
      await pumpEventQueue();

      // Assert
      expect(captured, ['/cache/raw_1.jpg']);
      expect(processing.requests, isEmpty);
      expect(deleted, [
        '/cache/raw_1.jpg',
        '/cache/raw_1.jpg.resized.jpg',
        '/cache/raw_1.jpg.processing',
      ]);
    });

    test('deletes a frame still processed when the page is closed without Done', () async {
      // Arrange
      await cubit.open();
      await cubit.capture();

      // Act
      await cubit.close();
      processing.finish();
      await pumpEventQueue();

      // Assert
      expect(cubit.state.photos, isEmpty);
      expect(deleted, [
        '/cache/raw_1.jpg',
        '/cache/raw_1.jpg.resized.jpg',
        '/cache/raw_1.jpg.processing',
      ]);
    });

    test('Done keeps a photo processed before the page closes', () async {
      // Arrange
      await cubit.open();
      await cubit.capture();

      // Act
      final finishing = cubit.finish();
      processing.finish();
      final photos = await finishing;
      await cubit.close();

      // Assert
      expect(photos, ['/cache/raw_1.jpg']);
      expect(deleted, isEmpty);
    });

    test('keeps the files of a processed photo', () async {
      // Arrange
      await cubit.open();

      // Act
      await cubit.capture();
      processing.finish();
      await pumpEventQueue();

      // Assert
      expect(deleted, isEmpty);
    });

    test('deletes a failed frame even when deleting one of its files fails', () async {
      // Arrange
      final attempts = <String>[];
      cubit = CameraCaptureCubit(
        camera: camera,
        orientationTracker: orientation,
        processPhoto: ProcessCapturedPhotoUseCase(processing),
        deletePhoto: (path) async {
          attempts.add(path);
          if (path.endsWith('.resized.jpg')) throw const FileSystemException('busy');
        },
        now: () => now,
      );
      await cubit.open();
      processing.error = const FormatException('broken');

      // Act
      await cubit.capture();
      processing.finish();
      await pumpEventQueue();

      // Assert
      expect(attempts, hasLength(3));
      expect(cubit.state.failedCaptureCount, 1);
    });
  });

  test('removes a photo and deletes its file', () async {
    // Arrange
    await cubit.open();
    await cubit.capture();
    await cubit.capture();
    processing.finish();
    await pumpEventQueue();

    // Act
    await cubit.remove('/cache/raw_1.jpg');

    // Assert
    expect(cubit.state.photos, ['/cache/raw_2.jpg']);
    expect(deleted, ['/cache/raw_1.jpg']);
  });

  test('removes a photo even when its file cannot be deleted', () async {
    // Arrange
    cubit = CameraCaptureCubit(
      camera: camera,
      orientationTracker: orientation,
      processPhoto: ProcessCapturedPhotoUseCase(processing),
      deletePhoto: (path) async => throw const FileSystemException('locked'),
      now: () => now,
    );
    await cubit.open();
    await cubit.capture();
    processing.finish();
    await pumpEventQueue();

    // Act
    await cubit.remove('/cache/raw_1.jpg');

    // Assert
    expect(cubit.state.photos, isEmpty);
  });

  test('deletes a removed photo from disk by default', () async {
    // Arrange
    final directory = await Directory.systemTemp.createTemp('photo_capture');
    addTearDown(() => directory.delete(recursive: true));
    final file = await File('${directory.path}/photo.jpg').writeAsString('jpeg');
    cubit = CameraCaptureCubit(
      camera: camera,
      orientationTracker: orientation,
      processPhoto: ProcessCapturedPhotoUseCase(processing),
      now: () => now,
    );

    // Act
    await cubit.remove(file.path);
    await cubit.remove('${directory.path}/missing.jpg');

    // Assert
    expect(await file.exists(), isFalse);
  });

  test('takes no more photos than maxCount, counting those still processed', () async {
    // Arrange
    cubit = CameraCaptureCubit(
      camera: camera,
      orientationTracker: orientation,
      processPhoto: ProcessCapturedPhotoUseCase(processing),
      maxCount: 1,
      now: () => now,
    );
    await cubit.open();

    // Act
    await cubit.capture();
    await cubit.capture();
    processing.finish();
    await pumpEventQueue();

    // Assert
    expect(processing.requests, hasLength(1));
    expect(cubit.state.photos, ['/cache/raw_1.jpg']);
  });

  test('finish waits for photos still being processed', () async {
    // Arrange
    await cubit.open();
    await cubit.capture();

    // Act
    final finishing = cubit.finish();
    processing.finish();
    final photos = await finishing;

    // Assert
    expect(photos, ['/cache/raw_1.jpg']);
  });

  group('controls', () {
    test('cycles the flash through off, auto, on and torch', () async {
      // Arrange
      await cubit.open();
      final seen = <CameraFlash>[];

      // Act
      for (var i = 0; i < 4; i++) {
        await cubit.cycleFlash();
        seen.add(camera.flash!);
      }

      // Assert
      expect(seen, [CameraFlash.auto, CameraFlash.on, CameraFlash.torch, CameraFlash.off]);
    });

    test('keeps zoom within the camera range', () async {
      // Arrange
      await cubit.open();

      // Act
      await cubit.setZoom(20);

      // Assert
      expect(cubit.state.zoom, 8.0);
      expect(camera.zoom, 8.0);
    });

    test('passes the focus point to the camera', () async {
      // Arrange
      await cubit.open();

      // Act
      await cubit.focusAt(const Offset(0.25, 0.75));

      // Assert
      expect(camera.focus, const Offset(0.25, 0.75));
    });
  });

  test('releases the camera when closed', () async {
    // Arrange
    await cubit.open();

    // Act
    await cubit.close();

    // Assert
    expect(camera.closeCount, 1);
  });

  group('lenses', () {
    setUp(() => camera.hasUltraWide = true);

    test('offers the ultra-wide but opens on the main lens at 1x', () async {
      // Act
      await cubit.open();

      // Assert
      expect((cubit.state.minZoom, cubit.state.zoom), (0.5, 1.0));
      expect(camera.isOnUltraWide, isFalse);
    });

    test('a zoom below 1x moves to the ultra-wide', () async {
      // Arrange
      await cubit.open();

      // Act
      await cubit.setZoom(0.5);

      // Assert
      expect(camera.switches, [0.5]);
      expect(camera.isOnUltraWide, isTrue);
      expect((cubit.state.zoom, cubit.state.isSwitchingLens), (0.5, false));
    });

    test('a zoom of 1x or more moves back to the main lens', () async {
      // Arrange
      await cubit.open();
      await cubit.setZoom(0.5);

      // Act
      await cubit.setZoom(1);

      // Assert
      expect(camera.switches, [0.5, 1.0]);
      expect(camera.isOnUltraWide, isFalse);
    });

    test('zooms within the ultra-wide without switching', () async {
      // Arrange
      await cubit.open();
      await cubit.setZoom(0.5);

      // Act
      await cubit.setZoom(0.8);

      // Assert
      expect(camera.switches, [0.5]);
      expect(camera.zoom, 0.8);
    });

    test('takes no photos and ignores the zoom while switching', () async {
      // Arrange
      await cubit.open();
      camera.pendingSwitch = Completer<void>();
      unawaited(cubit.setZoom(0.5));

      // Act
      await cubit.capture();
      await cubit.setZoom(2);

      // Assert
      expect(cubit.state.isSwitchingLens, isTrue);
      expect(cubit.state.canCapture, isFalse);
      expect(processing.requests, isEmpty);
      expect(camera.switches, [0.5]);
      camera.pendingSwitch?.complete();
    });

    test('a pinch stays on the lens in use and switches when it ends', () async {
      // Arrange
      await cubit.open();

      // Act
      await cubit.pinchZoom(0.7);
      final zoomDuringPinch = cubit.state.zoom;
      final switchesDuringPinch = List.of(camera.switches);
      await cubit.endPinch();

      // Assert
      expect(zoomDuringPinch, 1.0);
      expect(switchesDuringPinch, isEmpty);
      expect(camera.switches, [0.7]);
      expect(cubit.state.zoom, 0.7);
    });

    test('a pinch that stays within the lens does not switch when it ends', () async {
      // Arrange
      await cubit.open();

      // Act
      await cubit.pinchZoom(3);
      await cubit.endPinch();

      // Assert
      expect(camera.switches, isEmpty);
      expect(cubit.state.zoom, 3.0);
    });

    test('starts the camera over at 1x when a switch fails', () async {
      // Arrange
      await cubit.open();
      camera.switchError = Exception('lens');

      // Act
      await cubit.setZoom(0.5);
      await pumpEventQueue();

      // Assert
      expect(camera.openCount, 2);
      expect(cubit.state.status, CameraCaptureStatus.ready);
      expect((cubit.state.zoom, cubit.state.isSwitchingLens), (1.0, false));
    });

    test('pausing waits for a switch, then releases the new lens', () async {
      // Arrange
      await cubit.open();
      camera.pendingSwitch = Completer<void>();
      unawaited(cubit.setZoom(0.5));

      // Act
      final pausing = cubit.pause();
      camera.pendingSwitch?.complete();
      await pausing;

      // Assert
      expect(cubit.state.status, CameraCaptureStatus.paused);
      expect(camera.closeCount, 1);
    });

    test('closing waits for a switch, then releases the new lens', () async {
      // Arrange
      await cubit.open();
      camera.pendingSwitch = Completer<void>();
      unawaited(cubit.setZoom(0.5));

      // Act
      final closing = cubit.close();
      camera.pendingSwitch?.complete();
      await closing;

      // Assert
      expect(camera.closeCount, 1);
    });
  });

  group('review fixes', () {
    test('finish waits for a photo the camera is still taking', () async {
      // Arrange
      await cubit.open();
      camera.pendingPicture = Completer();
      final capturing = cubit.capture();

      // Act
      final finishing = cubit.finish();
      camera.pendingPicture!.complete();
      await pumpEventQueue();
      processing.finish();
      final photos = await finishing;
      await capturing;

      // Assert
      expect(photos, ['/cache/raw_1.jpg']);
    });

    test('takes no more photos once finishing', () async {
      // Arrange
      await cubit.open();
      await cubit.finish();

      // Act
      await cubit.capture();

      // Assert
      expect(processing.requests, isEmpty);
    });

    test('releases a camera that finishes starting after the page was closed', () async {
      // Arrange
      camera.pendingOpen = Completer();
      unawaited(cubit.open());

      // Act
      final closing = cubit.close();
      camera.pendingOpen!.complete((min: 1.0, max: 4.0));
      await closing;

      // Assert
      expect(camera.openCount, 1);
      expect(camera.closeCount, greaterThanOrEqualTo(1));
      expect(cubit.state.status, isNot(CameraCaptureStatus.ready));
    });

    test('releases the camera when the app went to the background while it was starting', () async {
      // Arrange
      camera.pendingOpen = Completer();
      final opening = cubit.open();

      // Act
      await cubit.pause();
      camera.pendingOpen!.complete((min: 1.0, max: 4.0));
      await opening;

      // Assert
      expect(cubit.state.status, CameraCaptureStatus.paused);
      expect(camera.closeCount, 1);
    });

    test('reopens on return after a pause that came while starting', () async {
      // Arrange
      camera.pendingOpen = Completer();
      final opening = cubit.open();
      await cubit.pause();
      camera.pendingOpen!.complete((min: 1.0, max: 4.0));
      await opening;
      camera.pendingOpen = null;

      // Act
      await cubit.resume();

      // Assert
      expect(camera.openCount, 2);
      expect(cubit.state.status, CameraCaptureStatus.ready);
    });

    test('stays paused and reopens on return when releasing the camera fails', () async {
      // Arrange
      camera.pendingOpen = Completer();
      camera.closeError = StateError('dispose failed');
      final opening = cubit.open();
      await cubit.pause();
      camera.pendingOpen!.complete((min: 1.0, max: 4.0));
      await opening;
      camera.pendingOpen = null;
      camera.closeError = null;

      // Act
      final pausedStatus = cubit.state.status;
      await cubit.resume();

      // Assert
      expect(pausedStatus, CameraCaptureStatus.paused);
      expect(camera.openCount, 2);
      expect(cubit.state.status, CameraCaptureStatus.ready);
    });

    test('closes even when releasing the camera fails', () async {
      // Arrange
      await cubit.open();
      camera.closeError = StateError('dispose failed');

      // Act
      await cubit.close();

      // Assert
      expect(camera.closeCount, 1);
      expect(cubit.isClosed, isTrue);
    });

    test('applies a flash mode chosen while the camera was starting', () async {
      // Arrange
      camera.pendingOpen = Completer();
      final opening = cubit.open();

      // Act
      await cubit.cycleFlash();
      camera.pendingOpen!.complete((min: 1.0, max: 4.0));
      await opening;

      // Assert
      expect(camera.openedFlash, CameraFlash.off);
      expect(camera.flash, CameraFlash.auto);
      expect(cubit.state.flash, CameraFlash.auto);
    });

    test('keeps working as portrait when the orientation sensor fails', () async {
      // Arrange
      await cubit.open();

      // Act
      orientation.controller.addError(StateError('no accelerometer'));
      await pumpEventQueue();
      await cubit.capture();
      processing.finish();
      await pumpEventQueue();

      // Assert
      expect(cubit.state.orientation, CaptureOrientation.portrait);
      expect(cubit.state.photos, ['/cache/raw_1.jpg']);
    });
  });
}
