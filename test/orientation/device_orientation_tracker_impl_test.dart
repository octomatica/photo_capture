import 'dart:math';

import 'package:photo_capture/src/orientation/device_orientation_tracker_impl.dart';
import 'package:photo_capture/src/capture_orientation.dart';
import 'package:flutter_test/flutter_test.dart';

const _g = 9.8;

/// Gravity for a phone held upright in its screen plane and turned [degrees] counter-clockwise.
Gravity _turned(double degrees) {
  final radians = degrees * pi / 180;
  return (x: _g * sin(radians), y: _g * cos(radians));
}

void main() {
  group('classifyOrientation', () {
    test('recognises each way of holding the phone', () {
      // Arrange
      final cases = {
        _turned(0): CaptureOrientation.portrait,
        _turned(90): CaptureOrientation.landscapeTopLeft,
        _turned(180): CaptureOrientation.portraitUpsideDown,
        _turned(-90): CaptureOrientation.landscapeTopRight,
      };

      for (final MapEntry(key: gravity, value: expected) in cases.entries) {
        // Act
        final orientation = classifyOrientation(gravity, CaptureOrientation.portraitUpsideDown);

        // Assert
        expect(orientation, expected, reason: '$gravity');
      }
    });

    test('switches from upright to each side once turned well past the diagonal', () {
      // Act + Assert
      expect(
        classifyOrientation(_turned(65), CaptureOrientation.portrait),
        CaptureOrientation.landscapeTopLeft,
      );
      expect(
        classifyOrientation(_turned(-65), CaptureOrientation.portrait),
        CaptureOrientation.landscapeTopRight,
      );
      expect(
        classifyOrientation(_turned(180), CaptureOrientation.portrait),
        CaptureOrientation.portraitUpsideDown,
      );
    });

    test('keeps the current orientation near the diagonal', () {
      // Act + Assert
      expect(
        classifyOrientation(_turned(55), CaptureOrientation.portrait),
        CaptureOrientation.portrait,
      );
      expect(
        classifyOrientation(_turned(35), CaptureOrientation.landscapeTopLeft),
        CaptureOrientation.landscapeTopLeft,
      );
    });

    test('keeps the current orientation while the phone lies nearly flat', () {
      // Act
      final orientation = classifyOrientation(
        (x: 2.0, y: -1.0),
        CaptureOrientation.landscapeTopRight,
      );

      // Assert
      expect(orientation, CaptureOrientation.landscapeTopRight);
    });
  });

  group('watch', () {
    test('emits only changes, starting from upright', () async {
      // Arrange
      final readings = [0.0, 5.0, 80.0, 85.0, 50.0, -100.0].map(_turned);
      final tracker = DeviceOrientationTrackerImpl.withGravity(
        () => Stream.fromIterable(readings),
      );

      // Act
      final emitted = await tracker.watch().toList();

      // Assert
      expect(emitted, [
        CaptureOrientation.portrait,
        CaptureOrientation.landscapeTopLeft,
        CaptureOrientation.landscapeTopRight,
      ]);
    });
  });
}
