import 'package:photo_capture/src/capture_orientation.dart';

/// Tells how the phone is physically held, even though the app UI is locked to portrait.
abstract interface class DeviceOrientationTracker {
  /// Emits the current orientation once it is known and then on every change. Starts the sensor
  /// on listen and stops it on cancel.
  Stream<CaptureOrientation> watch();
}
