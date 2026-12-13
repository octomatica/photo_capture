import 'package:photo_capture/src/processing/photo_scale_box.dart';
import 'package:photo_capture/src/photo_size_limit.dart';
import 'package:flutter_test/flutter_test.dart';

const _limit = PhotoSizeLimit(longSide: 2560, shortSide: 1440);

void main() {
  PhotoScaleBox fit(int width, int height, {bool isIOS = false, PhotoSizeLimit limit = _limit}) =>
      PhotoScaleBox.fit(width: width, height: height, limit: limit, isIOS: isIOS);

  group('fit', () {
    test('keeps a photo within the limit at its own size', () {
      // Act
      final box = fit(1440, 1920);

      // Assert
      expect((box.side, box.sampleSize), (1440, 1));
    });

    test('never enlarges a small photo', () {
      // Act
      final box = fit(300, 400);

      // Assert
      expect((box.side, box.sampleSize), (300, 1));
    });

    test('asks for the target short side and decodes Android frames at a fraction', () {
      // Act
      final box = fit(6048, 8064);

      // Assert
      expect((box.side, box.sampleSize), (1440, 4));
    });

    test('never asks for a box the codec would scale over the limit', () {
      // Measured on a Xiaomi 23122PCD1G: 1922×2560 with a 1440 box came out 1439×1918, and a
      // 1441 box would give 1441×1919, over the limit. One pixel short is the closest fit.
      // Act
      final box = fit(1922, 2560);

      // Assert
      expect(box.side, 1440);
    });

    test('is the same for a portrait and a landscape photo', () {
      // Act
      final portrait = fit(6048, 8064);
      final landscape = fit(8064, 6048);

      // Assert
      expect((portrait.side, portrait.sampleSize), (landscape.side, landscape.sampleSize));
    });

    test('shrinks an elongated photo by its long side', () {
      // 1440×5120 fits 2560 by its long side: half size, 720 on the short side.
      // Act
      final box = fit(1440, 5120);

      // Assert
      expect(box.side, inInclusiveRange(720, 721));
    });

    test('decodes at full size on iOS, which ignores the sample size', () {
      // Act
      final box = fit(6048, 8064, isIOS: true);

      // Assert
      expect(box.sampleSize, 1);
      expect(box.side, inInclusiveRange(1440, 1441));
    });
  });

  group('sampleSizeFor', () {
    test('decodes a frame at most twice as large at full size', () {
      expect(PhotoScaleBox.sampleSizeFor(2160, 1440), 1);
      expect(PhotoScaleBox.sampleSizeFor(2879, 1440), 1);
    });

    test('halves while the short side still covers the target', () {
      expect(PhotoScaleBox.sampleSizeFor(2880, 1440), 2);
      expect(PhotoScaleBox.sampleSizeFor(6048, 1440), 4);
    });

    test('decodes a 200 MP frame at an eighth', () {
      expect(PhotoScaleBox.sampleSizeFor(12240, 1440), 8);
    });
  });
}
