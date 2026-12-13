import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:image/image.dart' as img;

import 'package:photo_capture/src/capture_orientation.dart';
import 'package:photo_capture/src/photo_size_limit.dart';
import 'package:photo_capture/src/processing/photo_processing_service.dart';
import 'package:photo_capture/src/processing/jpeg_dimensions.dart';
import 'package:photo_capture/src/processing/photo_resizer.dart';

/// Prepares photos with the platform codec ([PhotoResizer]) and touches them in Dart only to
/// check the result and stamp a missing capture date, without decoding pixels. `package:image`
/// took 2–5 s per photo on mid-range Android phones, and "Done" waits for every photo.
///
/// The slow Dart path stays as a fallback: when the codec fails, or its result is over the
/// limit or still carries an EXIF orientation.
class PhotoProcessingServiceImpl implements PhotoProcessingService {
  final PhotoResizer _resizer;

  const PhotoProcessingServiceImpl(this._resizer);

  @override
  Future<String> process(
    String path, {
    required CaptureOrientation orientation,
    required PhotoSizeLimit limit,
    required int quality,
    DateTime? capturedAt,
  }) async {
    final isResized = await _resizer.resize(
      path,
      limit: limit,
      clockwiseDegrees: orientation.clockwiseDegrees,
      quality: quality,
    );
    final request = (
      path: path,
      // A resized photo is already turned; the fallback must not turn it again.
      clockwiseDegrees: isResized ? 0 : orientation.clockwiseDegrees,
      longSide: limit.longSide,
      shortSide: limit.shortSide,
      quality: quality,
      capturedAt: capturedAt == null ? null : _exifDate(capturedAt),
    );
    final isWithinLimit = isResized && await _isWithinLimit(path, limit);
    await Isolate.run(() => isWithinLimit ? _finishResized(request) : _process(request));
    return path;
  }

  static Future<bool> _isWithinLimit(String path, PhotoSizeLimit limit) async {
    final size = await readJpegDimensions(path);
    if (size == null) return false;
    return max(size.width, size.height) <= limit.longSide &&
        min(size.width, size.height) <= limit.shortSide;
  }
}

typedef _Request = ({
  String path,
  int clockwiseDegrees,
  int longSide,
  int shortSide,
  int quality,
  String? capturedAt,
});

/// EXIF `DateTimeOriginal` tag.
const _dateTimeOriginalTag = 0x9003;

const _uprightOrientation = 1;

/// Runs in a background isolate on a photo the platform codec already turned, fitted and
/// encoded. Only stamps a missing capture date into its EXIF; the pixels are not decoded.
void _finishResized(_Request request) {
  final bytes = File(request.path).readAsBytesSync();
  final exif = img.decodeJpgExif(bytes) ?? img.ExifData();
  if ((exif.imageIfd.orientation ?? _uprightOrientation) != _uprightOrientation) {
    return _process(request);
  }
  final capturedAt = request.capturedAt;
  if (capturedAt == null || exif.exifIfd.containsKey(_dateTimeOriginalTag)) return;
  exif.exifIfd[_dateTimeOriginalTag] = capturedAt;
  final stamped = img.injectJpgExif(bytes, exif);
  if (stamped == null) return _process(request);
  _replace(request.path, stamped);
}

/// Runs in a background isolate. Decodes the photo, turns it upright, fits it into the limit
/// and re-encodes it, all in Dart.
void _process(_Request request) {
  final file = File(request.path);
  final decoded = img.decodeJpg(file.readAsBytesSync());
  if (decoded == null) throw FormatException('Not a JPEG photo: ${request.path}');

  final upright = img.copyRotate(img.bakeOrientation(decoded), angle: request.clockwiseDegrees);
  final photo = _fit(upright, longSide: request.longSide, shortSide: request.shortSide);
  photo.exif.imageIfd.orientation = null;
  final capturedAt = request.capturedAt;
  if (capturedAt != null && !photo.exif.exifIfd.containsKey(_dateTimeOriginalTag)) {
    photo.exif.exifIfd[_dateTimeOriginalTag] = capturedAt;
  }
  _replace(request.path, img.encodeJpg(photo, quality: request.quality));
}

/// Writes to a temporary file first, so a failure never leaves a half-written photo at [path].
void _replace(String path, List<int> bytes) {
  final temporary = File('$path.processing');
  temporary.writeAsBytesSync(bytes, flush: true);
  temporary.renameSync(path);
}

img.Image _fit(img.Image image, {required int longSide, required int shortSide}) {
  final landscape = image.width >= image.height;
  final maxWidth = landscape ? longSide : shortSide;
  final maxHeight = landscape ? shortSide : longSide;
  final scale = min(maxWidth / image.width, maxHeight / image.height);
  if (scale >= 1) return image;
  return img.copyResize(
    image,
    width: (image.width * scale).round(),
    height: (image.height * scale).round(),
    interpolation: img.Interpolation.linear,
  );
}

String _exifDate(DateTime value) {
  String two(int number) => number.toString().padLeft(2, '0');
  return '${value.year}:${two(value.month)}:${two(value.day)} '
      '${two(value.hour)}:${two(value.minute)}:${two(value.second)}';
}
