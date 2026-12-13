import 'package:equatable/equatable.dart';
import 'package:photo_capture/src/capture_orientation.dart';

import 'package:photo_capture/src/camera/camera_gateway.dart';

enum CameraCaptureStatus {
  /// The camera is starting.
  opening,

  /// The preview is live and photos can be taken.
  ready,

  /// Released while the app is in the background.
  paused,

  /// The user denied camera access.
  accessDenied,

  /// The camera could not start.
  failed,
}

/// Zoom as the camera UI shows it: `1x`, `2x`, `0.6x`, `3.5x`.
String formatZoom(double zoom) {
  final rounded = double.parse(zoom.toStringAsFixed(1));
  return rounded == rounded.roundToDouble() ? '${rounded.toInt()}x' : '${rounded}x';
}

class CameraCaptureState extends Equatable {
  final CameraCaptureStatus status;

  /// Processed photos taken in this session, ready to be stored.
  final List<String> photos;

  /// Photos taken but still being turned upright and shrunk.
  final int processingCount;

  /// The shutter is pressed and the camera hasn't returned the frame yet.
  final bool isCapturing;

  /// The camera is moving to another lens. Its preview is gone until the new lens is open.
  final bool isSwitchingLens;

  final CameraFlash flash;
  final double zoom;
  final double minZoom;
  final double maxZoom;
  final CaptureOrientation orientation;

  /// Grows each time a photo is lost, so the page can tell the user once per failure.
  final int failedCaptureCount;

  const CameraCaptureState({
    this.status = CameraCaptureStatus.opening,
    this.photos = const [],
    this.processingCount = 0,
    this.isCapturing = false,
    this.isSwitchingLens = false,
    this.flash = CameraFlash.off,
    this.zoom = 1,
    this.minZoom = 1,
    this.maxZoom = 1,
    this.orientation = CaptureOrientation.portrait,
    this.failedCaptureCount = 0,
  });

  bool get canCapture => isLive && !isCapturing;

  /// The preview is showing and the camera takes commands.
  bool get isLive => status == CameraCaptureStatus.ready && !isSwitchingLens;

  /// Photos taken so far, counting those still being processed.
  int get takenCount => photos.length + processingCount;

  /// Zoom shortcuts the camera can reach: its widest zoom when it is an ultra-wide below 1x, 1x
  /// and 2x. Empty when the camera reaches neither the ultra-wide nor 2x.
  List<double> get zoomPresets {
    final hasWide = minZoom < 0.95;
    final hasTele = maxZoom >= 2;
    if (!hasWide && !hasTele) return const [];
    return [if (hasWide) minZoom, 1, if (hasTele) 2];
  }

  /// Index in [zoomPresets] of the shortcut the current zoom belongs to: the highest one at or
  /// below it, as in the system camera. Null when there are no shortcuts.
  int? get selectedZoomPreset {
    final presets = zoomPresets;
    if (presets.isEmpty) return null;
    final index = presets.lastIndexWhere((preset) => preset <= zoom + 0.01);
    return index < 0 ? 0 : index;
  }

  CameraCaptureState copyWith({
    CameraCaptureStatus? status,
    List<String>? photos,
    int? processingCount,
    bool? isCapturing,
    bool? isSwitchingLens,
    CameraFlash? flash,
    double? zoom,
    double? minZoom,
    double? maxZoom,
    CaptureOrientation? orientation,
    int? failedCaptureCount,
  }) => CameraCaptureState(
    status: status ?? this.status,
    photos: photos ?? this.photos,
    processingCount: processingCount ?? this.processingCount,
    isCapturing: isCapturing ?? this.isCapturing,
    isSwitchingLens: isSwitchingLens ?? this.isSwitchingLens,
    flash: flash ?? this.flash,
    zoom: zoom ?? this.zoom,
    minZoom: minZoom ?? this.minZoom,
    maxZoom: maxZoom ?? this.maxZoom,
    orientation: orientation ?? this.orientation,
    failedCaptureCount: failedCaptureCount ?? this.failedCaptureCount,
  );

  @override
  List<Object?> get props => [
    status,
    photos,
    processingCount,
    isCapturing,
    isSwitchingLens,
    flash,
    zoom,
    minZoom,
    maxZoom,
    orientation,
    failedCaptureCount,
  ];
}
