/// @docImport 'package:photo_capture/src/camera/camera_access_denied_exception.dart';
/// @docImport 'package:photo_capture/src/camera/camera_capture_cubit.dart';
library;

import 'package:flutter/widgets.dart';

enum CameraFlash { off, auto, on, torch }

/// Zoom range of the opened camera.
typedef CameraZoomRange = ({double min, double max});

/// Thin seam over the camera plugin so [CameraCaptureCubit] can be tested with a fake.
abstract interface class CameraGateway {
  /// Opens the back camera at 1x at its largest 4:3 photo size, delivering frames upright for a
  /// portrait phone on every platform. Returns the zoom range across all back lenses it can
  /// switch to, which reaches below 1x when there is an ultra-wide. Throws
  /// [CameraAccessDeniedException] when the user denied access.
  Future<CameraZoomRange> open({required CameraFlash flash});

  /// Zoom range of the lens in use. A level at the range's top belongs to the next lens up, unless
  /// this is the top lens.
  CameraZoomRange get lensZoomRange;

  /// Releases the lens in use and opens the one that covers [level], zoomed to it. The preview
  /// must not be shown meanwhile.
  Future<void> switchLens(double level);

  /// Releases the camera. Safe to call when it isn't open.
  Future<void> close();

  /// Takes a photo and returns the path of the JPEG the camera wrote.
  Future<String> takePicture();

  Future<void> setFlash(CameraFlash flash);

  /// Zooms within the lens in use; [level] is clamped to [lensZoomRange].
  Future<void> setZoom(double level);

  /// Focuses and meters at [point], given as fractions (0–1) of the preview's width and height.
  Future<void> focusAt(Offset point);

  /// The live preview, sized to the camera's aspect ratio. Only valid while the camera is open.
  Widget buildPreview();
}
