import 'dart:io';

import 'package:logging/logging.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';

import 'package:photo_capture/src/photo_size_limit.dart';
import 'package:photo_capture/src/processing/jpeg_dimensions.dart';
import 'package:photo_capture/src/processing/jpeg_orientation.dart';
import 'package:photo_capture/src/processing/photo_scale_box.dart';

/// Turns, shrinks and re-encodes a JPEG in place with the platform's image codec, which takes a
/// fraction of the time and memory `package:image` needs in Dart.
abstract interface class PhotoResizer {
  /// Rewrites the JPEG at [path]: upright by its EXIF orientation, turned [clockwiseDegrees]
  /// further, fitted into [limit] by long and short side (never enlarged) and encoded at
  /// [quality] (0–100). Its EXIF is kept, with the orientation tag reset.
  ///
  /// Returns false when it could not, leaving the file as it was: the file is not a JPEG, or
  /// the codec failed (logged). Never throws.
  Future<bool> resize(
    String path, {
    required PhotoSizeLimit limit,
    required int clockwiseDegrees,
    required int quality,
  });
}

/// Signature of [FlutterImageCompress.compressAndGetFile], replaced in tests.
typedef CompressFile =
    Future<Object?> Function(
      String path,
      String targetPath, {
      required int minWidth,
      required int minHeight,
      required int quality,
      required int inSampleSize,
    });

/// Signature of [readJpegDimensions], replaced in tests.
typedef ReadJpegSize = Future<({int width, int height})?> Function(String path);

/// Signature of [turnJpegByExif], replaced in tests.
typedef TurnJpeg = Future<bool> Function(String path, int clockwiseDegrees);

/// [PhotoResizer] over `flutter_image_compress` (ImageIO on iOS, `BitmapFactory` on Android).
/// One photo is handled at a time, so a quick series doesn't hold several full-size bitmaps
/// (48 MP on recent iPhones) at once.
///
/// The turn is written into the photo's EXIF orientation first, and the codec draws it upright
/// from there. The plugin's own `rotate` is not used: on an iPhone a photo turned with it came
/// out over the limit, and the slow Dart step had to fit it again.
class NativePhotoResizer implements PhotoResizer {
  final CompressFile _compress;
  final ReadJpegSize _readSize;
  final TurnJpeg _turn;
  final bool _isIOS;
  final _logger = Logger('NativePhotoResizer');
  Future<void> _previous = Future.value();

  // No parameters: flutter_modular reads a constructor's parameters from its signature text and
  // can't parse a function-typed one, so tests use [NativePhotoResizer.withCodec].
  NativePhotoResizer()
    : this.withCodec(
        _compressWithPlugin,
        readJpegDimensions,
        turnJpegByExif,
        isIOS: Platform.isIOS,
      );

  NativePhotoResizer.withCodec(
    this._compress,
    this._readSize,
    this._turn, {
    required bool isIOS,
  }) : _isIOS = isIOS;

  @override
  Future<bool> resize(
    String path, {
    required PhotoSizeLimit limit,
    required int clockwiseDegrees,
    required int quality,
  }) {
    final result = _previous.then((_) => _resize(path, limit, clockwiseDegrees, quality));
    _previous = result;
    return result;
  }

  Future<bool> _resize(String path, PhotoSizeLimit limit, int clockwiseDegrees, int quality) async {
    try {
      final size = await _readSize(path);
      if (size == null) return false;
      final degrees = clockwiseDegrees % 360;
      if (degrees != 0 && !await _turn(path, degrees)) return false;
      if (await _encode(path, size, limit, quality)) return true;
      // The caller now turns the photo itself, so take the turn out of its EXIF again.
      if (degrees != 0) await _turn(path, 360 - degrees);
      return false;
    } catch (error, stackTrace) {
      _logger.severe('Could not prepare photo for the platform codec', error, stackTrace);
      return false;
    }
  }

  /// Replaces the photo with the codec's fitted copy. Returns false, logged, when it fails.
  Future<bool> _encode(
    String path,
    ({int width, int height}) size,
    PhotoSizeLimit limit,
    int quality,
  ) async {
    final resized = '$path.resized.jpg';
    final box = PhotoScaleBox.fit(
      width: size.width,
      height: size.height,
      limit: limit,
      isIOS: _isIOS,
    );
    try {
      final result = await _compress(
        path,
        resized,
        minWidth: box.side,
        minHeight: box.side,
        quality: quality,
        inSampleSize: box.sampleSize,
      );
      if (result == null) throw StateError('The image codec returned no photo for $path');
      await File(resized).rename(path);
      return true;
    } catch (error, stackTrace) {
      _logger.severe('Could not resize photo natively', error, stackTrace);
      await _deleteIfExists(resized);
      return false;
    }
  }

  static Future<void> _deleteIfExists(String path) async {
    final file = File(path);
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (error, stackTrace) {
      Logger('NativePhotoResizer').severe('Could not delete $path', error, stackTrace);
    }
  }

  /// EXIF is kept for the capture date. The plugin always resets the orientation tag to normal
  /// in the copy, so the pixels must be turned upright here: on Android `autoCorrectionAngle`
  /// does that, and without it a sideways camera frame would lose its rotation (issue #266).
  /// iOS ignores the flag and always draws the photo upright.
  static Future<Object?> _compressWithPlugin(
    String path,
    String targetPath, {
    required int minWidth,
    required int minHeight,
    required int quality,
    required int inSampleSize,
  }) => FlutterImageCompress.compressAndGetFile(
    path,
    targetPath,
    minWidth: minWidth,
    minHeight: minHeight,
    quality: quality,
    inSampleSize: inSampleSize,
    autoCorrectionAngle: true,
    keepExif: true,
  );
}
