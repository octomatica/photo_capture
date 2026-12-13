import 'package:photo_capture/src/camera/camera_capture_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('zoomPresets', () {
    test('offers the ultra-wide, 1x and 2x when the camera reaches them', () {
      // Arrange
      const state = CameraCaptureState(minZoom: 0.6, maxZoom: 10);

      // Act
      final presets = state.zoomPresets;

      // Assert
      expect(presets, [0.6, 1, 2]);
    });

    test('drops the ultra-wide when the camera starts at 1x', () {
      // Arrange
      const state = CameraCaptureState(minZoom: 1, maxZoom: 8);

      // Act
      final presets = state.zoomPresets;

      // Assert
      expect(presets, [1, 2]);
    });

    test('drops 2x when the camera cannot zoom that far', () {
      // Arrange
      const state = CameraCaptureState(minZoom: 0.5, maxZoom: 1.8);

      // Act
      final presets = state.zoomPresets;

      // Assert
      expect(presets, [0.5, 1]);
    });

    test('offers nothing when the camera reaches neither', () {
      // Arrange
      const state = CameraCaptureState(minZoom: 1, maxZoom: 1.5);

      // Act
      final presets = state.zoomPresets;

      // Assert
      expect(presets, isEmpty);
    });
  });

  group('selectedZoomPreset', () {
    test('picks the highest shortcut at or below the zoom', () {
      // Arrange
      const states = [
        CameraCaptureState(minZoom: 0.5, maxZoom: 10, zoom: 0.5),
        CameraCaptureState(minZoom: 0.5, maxZoom: 10, zoom: 0.8),
        CameraCaptureState(minZoom: 0.5, maxZoom: 10, zoom: 1),
        CameraCaptureState(minZoom: 0.5, maxZoom: 10, zoom: 1.7),
        CameraCaptureState(minZoom: 0.5, maxZoom: 10, zoom: 5),
      ];

      // Act
      final selected = states.map((state) => state.selectedZoomPreset);

      // Assert
      expect(selected, [0, 0, 1, 1, 2]);
    });

    test('is null without shortcuts', () {
      // Arrange
      const state = CameraCaptureState(minZoom: 1, maxZoom: 1.5);

      // Act
      final selected = state.selectedZoomPreset;

      // Assert
      expect(selected, isNull);
    });
  });

  group('formatZoom', () {
    test('drops the fraction of whole zoom levels', () {
      // Act
      final labels = [1.0, 2.0, 0.6, 0.55, 3.46, 1.98].map(formatZoom);

      // Assert
      expect(labels, ['1x', '2x', '0.6x', '0.6x', '3.5x', '2x']);
    });
  });
}
