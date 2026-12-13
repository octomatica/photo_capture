import 'dart:math';
import 'dart:typed_data';

import 'package:photo_capture/src/photo_size_limit.dart';

/// What to ask the platform codec for, so that a photo comes out fitted into a size limit.
///
/// `flutter_image_compress` scales a photo until its short side fills a square box of [side]
/// pixels, and decodes it at 1/[sampleSize] of its size first (Android only). Both platforms
/// compute the scale in 32-bit floats and round the result down, so asking for the exact target
/// often gives a photo one pixel short (1439×1918). [PhotoScaleBox.fit] replays that arithmetic
/// for a few boxes around the target and picks the one that lands closest to it without going
/// over the limit.
class PhotoScaleBox {
  final int side;
  final int sampleSize;

  const PhotoScaleBox({required this.side, required this.sampleSize});

  /// The box for a [width]×[height] photo that must fit [limit] by long and short side.
  factory PhotoScaleBox.fit({
    required int width,
    required int height,
    required PhotoSizeLimit limit,
    required bool isIOS,
  }) {
    final shortSide = min(width, height);
    final longSide = max(width, height);
    final scale = min(limit.longSide / longSide, limit.shortSide / shortSide);
    if (scale >= 1) return PhotoScaleBox(side: shortSide, sampleSize: 1);
    final target = (shortSide * scale).floor();
    final sampleSize = isIOS ? 1 : sampleSizeFor(shortSide, target + 1);
    final candidates = [
      for (final sample in {sampleSize, max(1, sampleSize ~/ 2)})
        for (final side in [target + 1, target]) PhotoScaleBox(side: side, sampleSize: sample),
    ];
    return _closest(candidates, shortSide, longSide, limit, isIOS: isIOS) ??
        PhotoScaleBox(side: target, sampleSize: sampleSize);
  }

  /// The first of [candidates] whose predicted result is the largest still within [limit].
  static PhotoScaleBox? _closest(
    List<PhotoScaleBox> candidates,
    int shortSide,
    int longSide,
    PhotoSizeLimit limit, {
    required bool isIOS,
  }) {
    PhotoScaleBox? best;
    var bestShortSide = 0;
    for (final box in candidates) {
      final result = isIOS
          ? _scaledOnIOS(shortSide, longSide, box.side)
          : _scaledOnAndroid(shortSide, longSide, box.side, box.sampleSize);
      final fits = result.shortSide <= limit.shortSide && result.longSide <= limit.longSide;
      if (fits && result.shortSide > bestShortSide) {
        best = box;
        bestShortSide = result.shortSide;
      }
    }
    return best;
  }

  /// The largest power of two that still decodes [photoShortSide] to at least [shortSide], so a
  /// 200 MP frame never becomes an 800 MB bitmap.
  static int sampleSizeFor(int photoShortSide, int shortSide) {
    var sampleSize = 1;
    while (photoShortSide ~/ (sampleSize * 2) >= shortSide) {
      sampleSize *= 2;
    }
    return sampleSize;
  }
}

typedef _Sides = ({int shortSide, int longSide});

/// `BitmapCompressExt.kt`: `scale = max(1, min(w / minWidth, h / minHeight))`, then
/// `(w / scale).toInt()`, in `Float`, on the bitmap decoded at 1/[sampleSize].
_Sides _scaledOnAndroid(int shortSide, int longSide, int side, int sampleSize) {
  final sampledShort = (shortSide / sampleSize).ceil();
  final sampledLong = (longSide / sampleSize).ceil();
  final scale = max(1.0, _float(sampledShort / side));
  return (
    shortSide: _float(sampledShort / scale).truncate(),
    longSide: _float(sampledLong / scale).truncate(),
  );
}

/// `UIImage+scale.m`: `float ratio = fminf(1, minWidth / shortSide)`, then
/// `floor(ratio * side)` for each side, in `float`.
_Sides _scaledOnIOS(int shortSide, int longSide, int side) {
  final ratio = min(1.0, _float(side / shortSide));
  return (
    shortSide: _float(ratio * shortSide).floor(),
    longSide: _float(ratio * longSide).floor(),
  );
}

final _single = Float32List(1);

/// [value] rounded to a 32-bit float, as the plugins' native code holds it.
double _float(double value) {
  _single[0] = value;
  return _single[0];
}
