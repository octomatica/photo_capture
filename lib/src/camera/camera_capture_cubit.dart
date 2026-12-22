import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:photo_capture/src/camera/camera_access_denied_exception.dart';
import 'package:photo_capture/src/camera/camera_capture_state.dart';
import 'package:photo_capture/src/camera/camera_gateway.dart';
import 'package:photo_capture/src/capture_orientation.dart';
import 'package:photo_capture/src/orientation/device_orientation_tracker.dart';
import 'package:photo_capture/src/photo_capture_settings.dart';
import 'package:photo_capture/src/processing/process_captured_photo.dart';

/// Deletes the photo file at a path.
typedef DeletePhotoFile = Future<void> Function(String path);

class CameraCaptureCubit extends Cubit<CameraCaptureState> {
  final _logger = Logger('CameraCaptureCubit');

  final CameraGateway _camera;
  final DeviceOrientationTracker _orientationTracker;
  final ProcessCapturedPhotoUseCase _processPhoto;
  final DeletePhotoFile _deletePhoto;
  final PhotoCaptureSettings _settings;

  /// Most photos one session takes; null for no limit.
  final int? maxCount;

  /// Gets the path of every frame right after the shutter, before it is processed.
  final ValueChanged<String>? _onCaptured;
  final DateTime Function() _now;

  Future<void>? _opening;
  Future<void>? _lensSwitch;

  /// Where the pinch in progress wants to zoom, which may lie beyond the lens in use.
  double? _pinchTarget;
  StreamSubscription<CaptureOrientation>? _orientationSubscription;

  /// Captures from the shutter press until the photo is processed (or lost).
  final _pendingPhotos = <Future<void>>{};

  /// The app went to the background while the camera was starting, and has not come back yet.
  bool _pausedWhileOpening = false;

  /// [finish] or [close] was called: no more photos are taken and no camera is opened.
  bool _isFinishing = false;
  bool _isClosing = false;

  CameraCaptureCubit({
    required CameraGateway camera,
    required DeviceOrientationTracker orientationTracker,
    required ProcessCapturedPhotoUseCase processPhoto,
    PhotoCaptureSettings settings = const PhotoCaptureSettings(),
    DeletePhotoFile? deletePhoto,
    this.maxCount,
    ValueChanged<String>? onCaptured,
    DateTime Function()? now,
  }) : _camera = camera,
       _onCaptured = onCaptured,
       _orientationTracker = orientationTracker,
       _processPhoto = processPhoto,
       _deletePhoto = deletePhoto ?? _deleteFile,
       _settings = settings,
       _now = now ?? DateTime.now,
       super(const CameraCaptureState());

  /// Starts the camera. A call while it is already starting joins that start instead of opening
  /// the camera a second time, which crashes the Android plugin.
  Future<void> open() => _opening ??= _open().whenComplete(() => _opening = null);

  Future<void> _open() async {
    if (_isClosing) return;
    emit(state.copyWith(status: CameraCaptureStatus.opening));
    _orientationSubscription ??= _orientationTracker.watch().listen(
      (orientation) => emit(state.copyWith(orientation: orientation)),
      onError: (Object e, StackTrace st) =>
          _logger.severe('Orientation sensor failed, photos are kept as portrait', e, st),
      cancelOnError: true,
    );
    final flash = state.flash;
    final CameraZoomRange zoom;
    try {
      zoom = await _camera.open(flash: flash);
    } on CameraAccessDeniedException {
      if (!_isClosing) emit(state.copyWith(status: CameraCaptureStatus.accessDenied));
      return;
    } catch (e, st) {
      _logger.severe('Failed to open the camera', e, st);
      if (!_isClosing) emit(state.copyWith(status: CameraCaptureStatus.failed));
      return;
    }
    // Closed or sent to the background while starting: release the camera right away.
    if (_isClosing) return _releaseCamera();
    if (_pausedWhileOpening) return _pauseOpenCamera();
    emit(
      state.copyWith(
        status: CameraCaptureStatus.ready,
        // The camera starts at 1x; a lower minimum is an ultra-wide the user picks themselves.
        zoom: 1.0.clamp(zoom.min, zoom.max),
        minZoom: zoom.min,
        maxZoom: zoom.max,
      ),
    );
    // The flash was switched while the camera was starting.
    if (state.flash != flash) await _applyFlash(state.flash);
  }

  /// A camera that fails to close is logged and otherwise ignored: the state stays as it is, so a
  /// paused camera still reopens on [resume].
  Future<void> _releaseCamera() async {
    try {
      await _camera.close();
    } catch (e, st) {
      _logger.severe('Failed to release the camera', e, st);
    }
  }

  /// Releases the camera while the app is in the background. While the camera is starting the
  /// pause is only remembered: the permission prompt itself sends the app inactive and back during
  /// the first start, and closing then would open the camera a second time.
  Future<void> pause() async {
    await _lensSwitch;
    if (_opening != null) {
      _pausedWhileOpening = true;
      return;
    }
    if (state.status != CameraCaptureStatus.ready) return;
    await _pauseOpenCamera();
  }

  Future<void> _pauseOpenCamera() async {
    _pausedWhileOpening = false;
    emit(state.copyWith(status: CameraCaptureStatus.paused, isCapturing: false));
    await _releaseCamera();
  }

  Future<void> resume() async {
    _pausedWhileOpening = false;
    if (state.status == CameraCaptureStatus.paused) await open();
  }

  /// Takes a photo and processes it in the background, so the next one can be taken right away.
  /// Completes once the camera has taken the frame; [finish] waits for the processing.
  Future<void> capture() async {
    if (!state.canCapture || _isFinishing || _isFull) return;
    final shutterReleased = Completer<void>();
    final pending = _capture(shutterReleased);
    _pendingPhotos.add(pending);
    unawaited(pending.whenComplete(() => _pendingPhotos.remove(pending)));
    await shutterReleased.future;
  }

  /// Photos taken plus those still being taken or processed reach [maxCount].
  bool get _isFull {
    final limit = maxCount;
    return limit != null && state.photos.length + _pendingPhotos.length >= limit;
  }

  Future<void> _capture(Completer<void> shutterReleased) async {
    emit(state.copyWith(isCapturing: true));
    final orientation = state.orientation;
    final capturedAt = _now();

    final String path;
    try {
      path = await _camera.takePicture();
    } catch (e, st) {
      _logger.severe('Failed to take a photo', e, st);
      if (!isClosed) _emitFailedCapture(isCapturing: false);
      return;
    } finally {
      shutterReleased.complete();
    }
    _reportCaptured(path);
    // The page went away without "Done" (the host removed the route): nobody gets this frame.
    if (_isClosing) return _deleteFrame(path);

    emit(state.copyWith(isCapturing: false, processingCount: state.processingCount + 1));
    await _process(path, orientation, capturedAt);
  }

  Future<void> _process(String path, CaptureOrientation orientation, DateTime capturedAt) async {
    final result = await _processPhoto(
      path: path,
      orientation: orientation,
      capturedAt: capturedAt,
      settings: _settings,
    );
    // Closing without "Done": the photo is not returned to anyone, so it is deleted like a
    // failed one. "Done" waits in [finish] for every photo before the page closes.
    if (_isClosing || result.isError()) await _deleteFrame(path);
    if (_isClosing) return;
    final processingCount = state.processingCount - 1;
    result.fold(
      (processed) => emit(
        state.copyWith(photos: [...state.photos, processed], processingCount: processingCount),
      ),
      (_) => _emitFailedCapture(processingCount: processingCount),
    );
  }

  void _reportCaptured(String path) {
    try {
      _onCaptured?.call(path);
    } catch (e, st) {
      _logger.severe('The capture callback failed for $path', e, st);
    }
  }

  /// Deletes a frame that never became a photo, with the temporary files its processing writes
  /// next to it, so a full-size frame with its EXIF is not left in the cache.
  Future<void> _deleteFrame(String path) async {
    for (final file in [path, '$path.resized.jpg', '$path.processing']) {
      try {
        await _deletePhoto(file);
      } catch (e, st) {
        _logger.severe('Failed to delete a frame that was not kept: $file', e, st);
      }
    }
  }

  void _emitFailedCapture({bool? isCapturing, int? processingCount}) => emit(
    state.copyWith(
      isCapturing: isCapturing,
      processingCount: processingCount,
      failedCaptureCount: state.failedCaptureCount + 1,
    ),
  );

  Future<void> remove(String path) async {
    emit(state.copyWith(photos: state.photos.where((photo) => photo != path).toList()));
    try {
      await _deletePhoto(path);
    } catch (e, st) {
      _logger.severe('Failed to delete a removed photo: $path', e, st);
    }
  }

  static Future<void> _deleteFile(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }

  /// Stops taking photos, waits for those still being taken or processed and returns everything
  /// taken in this session.
  Future<List<String>> finish() async {
    _isFinishing = true;
    while (_pendingPhotos.isNotEmpty) {
      await Future.wait(_pendingPhotos.toList());
    }
    return state.photos;
  }

  /// Switches to the next flash mode. While the camera is starting the mode is applied once it is
  /// ready.
  Future<void> cycleFlash() async {
    const order = CameraFlash.values;
    final next = order[(order.indexOf(state.flash) + 1) % order.length];
    emit(state.copyWith(flash: next));
    if (state.status == CameraCaptureStatus.ready) await _applyFlash(next);
  }

  Future<void> _applyFlash(CameraFlash flash) async {
    try {
      await _camera.setFlash(flash);
    } catch (e, st) {
      _logger.severe('Failed to set flash to $flash', e, st);
    }
  }

  /// Zooms to [level], switching lenses when the lens in use doesn't cover it.
  Future<void> setZoom(double level) async {
    if (!state.isLive) return;
    final zoom = level.clamp(state.minZoom, state.maxZoom);
    if (!_lensCovers(zoom)) return _startLensSwitch(zoom);
    if (zoom != state.zoom) await _zoomWithinLens(zoom);
  }

  /// Zooms while a pinch is in progress, staying on the lens in use: switching lenses mid-pinch
  /// would freeze the preview under the user's fingers. [endPinch] moves to the right lens.
  Future<void> pinchZoom(double level) async {
    if (!state.isLive) return;
    final target = level.clamp(state.minZoom, state.maxZoom);
    _pinchTarget = target;
    final lens = _camera.lensZoomRange;
    final zoom = target.clamp(lens.min, lens.max);
    if (zoom != state.zoom) await _zoomWithinLens(zoom);
  }

  /// Finishes a pinch, moving to the lens that covers where it wanted to zoom.
  Future<void> endPinch() async {
    final target = _pinchTarget;
    _pinchTarget = null;
    if (target != null && state.isLive && !_lensCovers(target)) await _startLensSwitch(target);
  }

  /// Whether the lens in use covers [level]. A level at a lens's top belongs to the next lens up.
  bool _lensCovers(double level) {
    final lens = _camera.lensZoomRange;
    return level >= lens.min && (level < lens.max || lens.max >= state.maxZoom);
  }

  Future<void> _zoomWithinLens(double zoom) async {
    emit(state.copyWith(zoom: zoom));
    try {
      await _camera.setZoom(zoom);
    } catch (e, st) {
      _logger.severe('Failed to set zoom to $zoom', e, st);
    }
  }

  /// Moves to the lens that covers [zoom]. [pause] and [close] wait for it, so they release the
  /// lens it opens.
  Future<void> _startLensSwitch(double zoom) =>
      _lensSwitch ??= _switchLens(zoom).whenComplete(() => _lensSwitch = null);

  Future<void> _switchLens(double zoom) async {
    emit(state.copyWith(zoom: zoom, isSwitchingLens: true));
    try {
      await _camera.switchLens(zoom);
      if (!isClosed) emit(state.copyWith(isSwitchingLens: false));
    } catch (e, st) {
      _logger.severe('Failed to switch lenses for zoom $zoom', e, st);
      if (_isClosing) return;
      // The lens in use is already released: start the camera over at 1x.
      emit(state.copyWith(status: CameraCaptureStatus.opening, isSwitchingLens: false));
      unawaited(open());
    }
  }

  /// Focuses at [point], given as fractions (0–1) of the preview's width and height.
  Future<void> focusAt(Offset point) async {
    if (!state.isLive) return;
    try {
      await _camera.focusAt(point);
    } catch (e, st) {
      _logger.severe('Failed to focus at $point', e, st);
    }
  }

  /// Releases the camera, waiting for a start in progress so the camera it opens is released too.
  @override
  Future<void> close() async {
    _isClosing = true;
    _isFinishing = true;
    await _orientationSubscription?.cancel();
    await _lensSwitch;
    await _opening;
    await _releaseCamera();
    return super.close();
  }
}
