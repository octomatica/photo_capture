import 'package:logging/logging.dart';
import 'package:result_dart/result_dart.dart';

import 'package:photo_capture/src/capture_orientation.dart';
import 'package:photo_capture/src/photo_capture_settings.dart';
import 'package:photo_capture/src/processing/photo_processing_service.dart';

/// Prepares a photo picked from the gallery for storage with the same size and quality policy as
/// in-app camera photos: upright by its own EXIF orientation, within [PhotoCaptureSettings] by
/// long and short side and at its JPEG quality. Its EXIF capture date is kept; a photo without
/// one gets none, so the watermark never shows the time it was picked as the time it was taken.
class ProcessPickedPhotoUseCase {
  final _logger = Logger('ProcessPickedPhotoUseCase');

  final PhotoProcessingService _service;

  ProcessPickedPhotoUseCase(this._service);

  AsyncResult<String, Object> call({
    required String path,
    PhotoCaptureSettings settings = const PhotoCaptureSettings(),
  }) async {
    try {
      final processed = await _service.process(
        path,
        // The photo's own EXIF orientation is baked in; no further turn.
        orientation: CaptureOrientation.portrait,
        limit: settings.sizeLimit,
        quality: settings.quality,
      );
      return processed.toSuccess();
    } catch (e, st) {
      _logger.severe('Failed to process picked photo: $path', e, st);
      return e.toFailure();
    }
  }
}
