import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:photo_capture/src/camera/camera_access_denied_exception.dart';
import 'package:photo_capture/src/camera/camera_gateway.dart';

/// [CameraGateway] on the `camera` plugin, using the back camera without audio.
///
/// On iOS the plugin lists the back lenses as separate cameras, so the ultra-wide is reached by
/// switching to it. Android usually exposes the back lenses as one camera whose minimum zoom is
/// already below 1x, and then no switching is needed.
class CameraGatewayImpl implements CameraGateway {
  /// Error codes the plugin reports when the user denied or the system restricted camera access.
  static const _accessDeniedCodes = {
    'CameraAccessDenied',
    'CameraAccessDeniedWithoutPrompt',
    'CameraAccessRestricted',
  };

  /// What the ultra-wide shows at its own 1x, relative to the main lens. 0.5x on every iPhone
  /// with an ultra-wide.
  static const _ultraWideZoom = 0.5;

  CameraController? _controller;
  _Lenses? _lenses;
  bool _isOnUltraWide = false;
  CameraFlash _flash = CameraFlash.off;

  CameraController get _openController {
    final controller = _controller;
    if (controller == null) throw StateError('The camera is not open');
    return controller;
  }

  @override
  Future<CameraZoomRange> open({required CameraFlash flash}) async {
    await close();
    _flash = flash;
    final cameras = await availableCameras();
    final controller = await _openLens(_mainBackCamera(cameras));
    final mainZoom = (
      min: await controller.getMinZoomLevel(),
      max: await controller.getMaxZoomLevel(),
    );
    final ultraWide = mainZoom.min < 1 ? null : _ultraWideCamera(cameras);
    _lenses = (main: mainZoom, ultraWide: ultraWide);
    _isOnUltraWide = false;
    _controller = controller;
    return ultraWide == null ? mainZoom : (min: _ultraWideZoom, max: mainZoom.max);
  }

  @override
  CameraZoomRange get lensZoomRange {
    final lenses = _lenses;
    if (lenses == null) throw StateError('The camera is not open');
    return _isOnUltraWide ? (min: _ultraWideZoom, max: 1.0) : lenses.main;
  }

  @override
  Future<void> switchLens(double level) async {
    final lenses = _lenses;
    if (lenses == null) throw StateError('The camera is not open');
    final ultraWide = level < 1 ? lenses.ultraWide : null;
    await _closeController();
    final cameras = await availableCameras();
    _controller = await _openLens(ultraWide ?? _mainBackCamera(cameras));
    _isOnUltraWide = ultraWide != null;
    await setZoom(level);
  }

  @override
  Future<void> close() async {
    _lenses = null;
    await _closeController();
  }

  Future<void> _closeController() async {
    final controller = _controller;
    _controller = null;
    await controller?.dispose();
  }

  /// Opens [camera] ready to take photos, disposing it again if that fails.
  Future<CameraController> _openLens(CameraDescription camera) async {
    final controller = CameraController(
      camera,
      // Every other preset is a 16:9 video size (or 4:3 at 640×480); only `max` gives the 4:3
      // frame of the system camera. It can be the full sensor (48 MP on recent iPhones), so
      // `NativePhotoResizer` shrinks it with the platform codec.
      ResolutionPreset.max,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    try {
      await controller.initialize();
      // The app is portrait-locked and photos are turned upright by how the phone is held
      // (`DeviceOrientationTracker`). Without the lock the iOS plugin turns frames by the
      // physical orientation itself, and landscape photos would be turned twice.
      await controller.lockCaptureOrientation(DeviceOrientation.portraitUp);
      await controller.setFlashMode(_toFlashMode(_flash));
      return controller;
    } on CameraException catch (e) {
      await controller.dispose();
      if (_accessDeniedCodes.contains(e.code)) throw const CameraAccessDeniedException();
      rethrow;
    } catch (_) {
      await controller.dispose();
      rethrow;
    }
  }

  @override
  Future<String> takePicture() async => (await _openController.takePicture()).path;

  /// Applies [flash] to the lens in use, and to any lens opened later.
  @override
  Future<void> setFlash(CameraFlash flash) async {
    _flash = flash;
    await _controller?.setFlashMode(_toFlashMode(flash));
  }

  @override
  Future<void> setZoom(double level) {
    final range = lensZoomRange;
    final clamped = level.clamp(range.min, range.max);
    return _openController.setZoomLevel(_isOnUltraWide ? clamped / _ultraWideZoom : clamped);
  }

  @override
  Future<void> focusAt(Offset point) async {
    final controller = _openController;
    await controller.setFocusPoint(point);
    await controller.setExposurePoint(point);
  }

  @override
  Widget buildPreview() => CameraPreview(_openController);

  /// The back camera photos are taken with at 1x: the wide lens where the plugin tells lenses
  /// apart (iOS), otherwise the first back camera.
  static CameraDescription _mainBackCamera(List<CameraDescription> cameras) {
    final back = cameras.where((camera) => camera.lensDirection == CameraLensDirection.back);
    return back.where((camera) => camera.lensType == CameraLensType.wide).firstOrNull ??
        back.firstOrNull ??
        cameras.first;
  }

  static CameraDescription? _ultraWideCamera(List<CameraDescription> cameras) => cameras
      .where(
        (camera) =>
            camera.lensDirection == CameraLensDirection.back &&
            camera.lensType == CameraLensType.ultraWide,
      )
      .firstOrNull;

  static FlashMode _toFlashMode(CameraFlash flash) => switch (flash) {
    CameraFlash.off => FlashMode.off,
    CameraFlash.auto => FlashMode.auto,
    CameraFlash.on => FlashMode.always,
    CameraFlash.torch => FlashMode.torch,
  };
}

/// Zoom of the main back lens, and the separate ultra-wide camera to switch to below 1x, if any.
typedef _Lenses = ({CameraZoomRange main, CameraDescription? ultraWide});
