import 'package:photo_capture/src/capture_orientation.dart';
import 'package:photo_capture/src/photo_size_limit.dart';

abstract interface class PhotoProcessingService {
  /// Turns the JPEG at [path] upright for [orientation], shrinks it to fit [limit], stamps
  /// [capturedAt] as its EXIF capture date when the photo has none, and re-encodes it in place
  /// at [quality] (0–100). Without [capturedAt] a photo with no capture date keeps none, so the
  /// watermark is not stamped with a wrong time. Returns [path].
  Future<String> process(
    String path, {
    required CaptureOrientation orientation,
    required PhotoSizeLimit limit,
    required int quality,
    DateTime? capturedAt,
  });
}
