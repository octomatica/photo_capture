/// In-app camera and photo preparation: takes photos in a series or picks them from the gallery,
/// turns them upright by how the phone was held, shrinks and re-encodes them with the platform
/// codec, and shows them full screen. Knows nothing about forms, storage or upload.
library;

export 'src/camera/camera_access_denied_exception.dart';
export 'src/camera/camera_gateway.dart' show CameraFlash, CameraGateway, CameraZoomRange;
export 'src/capture_orientation.dart';
export 'src/orientation/device_orientation_tracker.dart';
export 'src/photo_capture.dart';
export 'src/photo_capture_settings.dart';
export 'src/photo_capture_strings.dart';
export 'src/photo_size_limit.dart';
export 'src/processing/photo_processing_service.dart';
export 'src/processing/photo_processing_service_impl.dart';
export 'src/processing/photo_resizer.dart' show NativePhotoResizer, PhotoResizer;
export 'src/viewer/custom_multi_image_provider.dart';
export 'src/viewer/photo_viewer.dart';
