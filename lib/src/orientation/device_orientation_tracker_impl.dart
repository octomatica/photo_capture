import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'package:photo_capture/src/capture_orientation.dart';
import 'package:photo_capture/src/orientation/device_orientation_tracker.dart';

/// Gravity on the phone's x/y axes in m/s², with the Android sign convention `sensors_plus` uses
/// on both platforms: an axis pointing up reads about +9.8.
typedef Gravity = ({double x, double y});

class DeviceOrientationTrackerImpl implements DeviceOrientationTracker {
  final Stream<Gravity> Function() _gravity;

  DeviceOrientationTrackerImpl() : _gravity = _accelerometer;

  @visibleForTesting
  DeviceOrientationTrackerImpl.withGravity(this._gravity);

  static Stream<Gravity> _accelerometer() =>
      accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval).map(
        (event) => (x: event.x, y: event.y),
      );

  @override
  Stream<CaptureOrientation> watch() {
    var current = CaptureOrientation.portrait;
    return _gravity().map((gravity) => current = classifyOrientation(gravity, current)).distinct();
  }
}

/// Below this much gravity across the screen the phone is close to flat and its turn is unclear.
const _flatThreshold = 3.0;

/// How far past the 45° boundary the phone has to turn before the orientation changes, so it
/// doesn't flicker while held near a diagonal.
const _hysteresisDegrees = 15.0;

/// Picks how the phone is held from [gravity], keeping [current] while the phone lies nearly flat
/// or sits close to a boundary between two orientations.
@visibleForTesting
CaptureOrientation classifyOrientation(Gravity gravity, CaptureOrientation current) {
  if (sqrt(gravity.x * gravity.x + gravity.y * gravity.y) < _flatThreshold) return current;

  // 0° upright, 90° top edge left, ±180° upside down, -90° top edge right.
  final angle = atan2(gravity.x, gravity.y) * 180 / pi;
  if (_distance(angle, _centerOf(current)) <= 45 + _hysteresisDegrees) return current;

  return CaptureOrientation.values.reduce(
    (best, next) =>
        _distance(angle, _centerOf(next)) < _distance(angle, _centerOf(best)) ? next : best,
  );
}

double _centerOf(CaptureOrientation orientation) => switch (orientation) {
  CaptureOrientation.portrait => 0,
  CaptureOrientation.landscapeTopLeft => 90,
  CaptureOrientation.portraitUpsideDown => 180,
  CaptureOrientation.landscapeTopRight => -90,
};

/// Angular distance between two angles in degrees, 0–180.
double _distance(double a, double b) {
  final difference = (a - b).abs() % 360;
  return difference > 180 ? 360 - difference : difference;
}
