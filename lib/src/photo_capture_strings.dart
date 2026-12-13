import 'package:flutter/widgets.dart';

/// User-facing texts of the in-app camera. The defaults are English; a host app passes its own
/// translations through [PhotoCaptureStringsScope] (or `PhotoCapture`), so the package needs no
/// localization library.
class PhotoCaptureStrings {
  final String captureFailed;
  final String flash;
  final String takePhoto;
  final String done;
  final String permissionDenied;
  final String openSettings;
  final String openFailed;
  final String retry;
  final String deletePhoto;

  const PhotoCaptureStrings({
    this.captureFailed = 'The photo was not saved. Please take it again.',
    this.flash = 'Flash',
    this.takePhoto = 'Take photo',
    this.done = 'Done',
    this.permissionDenied =
        'Camera permission denied. Please grant the app the necessary permissions in device '
        'settings.',
    this.openSettings = 'Settings',
    this.openFailed = 'Could not start the camera.',
    this.retry = 'Retry',
    this.deletePhoto = 'Delete photo',
  });

  /// The texts of the nearest [PhotoCaptureStringsScope], or the English defaults.
  static PhotoCaptureStrings of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PhotoCaptureStringsScope>()?.strings ??
      const PhotoCaptureStrings();
}

/// Provides [PhotoCaptureStrings] to the camera widgets below it.
class PhotoCaptureStringsScope extends InheritedWidget {
  final PhotoCaptureStrings strings;

  const PhotoCaptureStringsScope({super.key, required this.strings, required super.child});

  @override
  bool updateShouldNotify(PhotoCaptureStringsScope oldWidget) => strings != oldWidget.strings;
}
