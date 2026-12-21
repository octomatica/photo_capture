import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:photo_capture/src/camera/camera_capture_cubit.dart';
import 'package:photo_capture/src/camera/camera_capture_page.dart';
import 'package:photo_capture/src/camera/camera_gateway.dart';
import 'package:photo_capture/src/camera/camera_gateway_impl.dart';
import 'package:photo_capture/src/orientation/device_orientation_tracker.dart';
import 'package:photo_capture/src/orientation/device_orientation_tracker_impl.dart';
import 'package:photo_capture/src/photo_capture_settings.dart';
import 'package:photo_capture/src/photo_capture_strings.dart';
import 'package:photo_capture/src/processing/photo_processing_service.dart';
import 'package:photo_capture/src/processing/photo_processing_service_impl.dart';
import 'package:photo_capture/src/processing/photo_resizer.dart';
import 'package:photo_capture/src/processing/process_captured_photo.dart';
import 'package:photo_capture/src/processing/process_picked_photo.dart';
import 'package:result_dart/result_dart.dart';

/// Signature of [ImagePicker.pickMultiImage], replaced in tests.
typedef PickImages =
    Future<List<String>> Function({
      required double maxWidth,
      required double maxHeight,
      required int imageQuality,
    });

/// Entry point of the package: takes photos with the in-app camera or picks them from the
/// gallery, and returns the paths of JPEGs that are upright, fitted into
/// [PhotoCaptureSettings.sizeLimit] and encoded at [PhotoCaptureSettings.quality].
///
/// Photos stay where the camera plugin or the picker put them (the app's cache). Moving them to
/// permanent storage, watermarking and uploading are the host app's job.
///
/// Keep one instance per app: it serializes the platform codec, so a quick series of photos
/// never holds several full-size bitmaps at once.
class PhotoCapture {
  final CameraGateway Function() _camera;
  final DeviceOrientationTracker Function() _orientationTracker;
  final ProcessCapturedPhotoUseCase _processCaptured;
  final ProcessPickedPhotoUseCase _processPicked;
  final PickImages _pickImages;
  final PhotoCaptureStrings Function() _strings;

  /// [strings] is read every time the camera opens, so it can follow the app's current locale.
  PhotoCapture({
    PhotoCaptureStrings Function()? strings,
    PhotoProcessingService? processing,
    CameraGateway Function()? camera,
    DeviceOrientationTracker Function()? orientationTracker,
    PickImages? pickImages,
  }) : this._(
         processing ?? PhotoProcessingServiceImpl(NativePhotoResizer()),
         strings: strings ?? () => const PhotoCaptureStrings(),
         camera: camera ?? CameraGatewayImpl.new,
         orientationTracker: orientationTracker ?? DeviceOrientationTrackerImpl.new,
         pickImages: pickImages ?? _pickWithImagePicker,
       );

  PhotoCapture._(
    PhotoProcessingService processing, {
    required PhotoCaptureStrings Function() strings,
    required CameraGateway Function() camera,
    required DeviceOrientationTracker Function() orientationTracker,
    required PickImages pickImages,
  }) : _strings = strings,
       _camera = camera,
       _orientationTracker = orientationTracker,
       _pickImages = pickImages,
       _processCaptured = ProcessCapturedPhotoUseCase(processing),
       _processPicked = ProcessPickedPhotoUseCase(processing);

  /// Opens the in-app camera full screen and returns the photos taken, empty if none.
  ///
  /// [minCount] is shown next to the count of photos taken (0 hides it). [onPhotosChanged] gets
  /// every photo taken so far as soon as one is added or removed, so the caller can keep a draft
  /// even if the app is killed while the camera is open. A photo removed in the camera is
  /// deleted. With [maxCount] the camera closes by itself once that many photos are taken, so
  /// `maxCount: 1` takes a single photo.
  ///
  /// [onPhotoCaptured] gets the path of every frame right after the shutter, before it is
  /// processed (processing rewrites the file at the same path, which [onPhotosChanged] then
  /// reports). A host that must clean up after an app killed mid-series records it there: until
  /// processing ends the frame is full size with its EXIF, and a frame that fails to process is
  /// deleted by the camera and never reaches [onPhotosChanged].
  Future<List<String>> takePhotos(
    BuildContext context, {
    PhotoCaptureSettings settings = const PhotoCaptureSettings(),
    int minCount = 0,
    int? maxCount,
    ValueChanged<List<String>>? onPhotosChanged,
    ValueChanged<String>? onPhotoCaptured,
  }) async {
    final camera = _camera();
    final cubit = CameraCaptureCubit(
      camera: camera,
      orientationTracker: _orientationTracker(),
      processPhoto: _processCaptured,
      settings: settings,
      maxCount: maxCount,
      onCaptured: onPhotoCaptured,
    );
    final photos = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (context) => CameraCapturePage(
          cubit: cubit,
          camera: camera,
          minCount: minCount,
          onPhotosChanged: onPhotosChanged,
          strings: _strings(),
        ),
      ),
    );
    return photos ?? const [];
  }

  /// Lets the user pick photos from the system gallery, sized like in-app camera photos. A photo
  /// that can't be processed is kept as the picker returned it.
  ///
  /// The picker scales a photo before its EXIF orientation is applied, so it gets a square box
  /// of the long side: a portrait photo is never squeezed, and full-size photos are shrunk by the
  /// platform before they reach the Dart decoder. Processing then fits the upright photo by long
  /// and short side.
  Future<List<String>> pickFromGallery({
    PhotoCaptureSettings settings = const PhotoCaptureSettings(),
  }) async {
    final longSide = settings.sizeLimit.longSide.toDouble();
    final picked = await _pickImages(
      maxWidth: longSide,
      maxHeight: longSide,
      imageQuality: settings.quality,
    );
    return [
      for (final path in picked)
        await _processPicked(path: path, settings: settings).getOrDefault(path),
    ];
  }

  static Future<List<String>> _pickWithImagePicker({
    required double maxWidth,
    required double maxHeight,
    required int imageQuality,
  }) async => [
    for (final file in await ImagePicker().pickMultiImage(
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      imageQuality: imageQuality,
    ))
      file.path,
  ];
}
