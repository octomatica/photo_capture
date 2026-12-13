import 'package:logging/logging.dart';
import 'package:result_dart/result_dart.dart';

import 'package:photo_capture/src/capture_orientation.dart';
import 'package:photo_capture/src/photo_capture_settings.dart';
import 'package:photo_capture/src/processing/photo_processing_service.dart';

/// Prepares a photo taken with the in-app camera for storage: upright, within the size limit and
/// at the JPEG quality of [PhotoCaptureSettings], with an EXIF capture date (a host app may
/// watermark the photo with it).
class ProcessCapturedPhotoUseCase {
  final _logger = Logger('ProcessCapturedPhotoUseCase');

  final PhotoProcessingService _service;

  ProcessCapturedPhotoUseCase(this._service);

  AsyncResult<String, Object> call({
    required String path,
    required CaptureOrientation orientation,
    required DateTime capturedAt,
    PhotoCaptureSettings settings = const PhotoCaptureSettings(),
  }) async {
    try {
      final processed = await _service.process(
        path,
        orientation: orientation,
        limit: settings.sizeLimit,
        quality: settings.quality,
        capturedAt: capturedAt,
      );
      return processed.toSuccess();
    } catch (e, st) {
      _logger.severe('Failed to process captured photo: $path', e, st);
      return e.toFailure();
    }
  }
}
