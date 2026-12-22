# photo_capture

In-app camera and photo preparation for field apps: takes photos in a series (or one at a time)
or picks them from the gallery, turns them upright by how the phone was held, shrinks and
re-encodes them with the platform codec, and shows them full screen. It knows nothing about forms,
storage, upload or localization libraries.

Used by Field First (`octomatica/field_first_flutter`) and field1.pro (`octomatica/field1.pro`).

## Add it

A host app depends on it by git and pins a commit (the repository is public, so no token is
needed):

```yaml
dependencies:
  photo_capture:
    git:
      url: https://github.com/octomatica/photo_capture.git
      ref: <commit of main>
```

## Use it

Keep one `PhotoCapture` per app (register it as a singleton): it serializes the platform codec,
so a quick series never holds several full-size bitmaps at once.

```dart
final photoCapture = PhotoCapture(strings: () => PhotoCaptureStrings(done: 'done'.tr()));

// A series; the camera stops at maxCount and closes by itself when it is reached.
final paths = await photoCapture.takePhotos(
  context,
  settings: const PhotoCaptureSettings(
    sizeLimit: PhotoSizeLimit(longSide: 1920, shortSide: 1080),
    quality: 60,
  ),
  minCount: 2,
  onPhotosChanged: saveDraft,
);

final picked = await photoCapture.pickFromGallery(settings: settings);
showPhotoViewer(context, CustomMultiImageProvider([for (final p in paths) FileImage(File(p))]));
```

- Returned photos stay where the camera plugin or the picker wrote them (the app's cache).
  Moving them to permanent storage, watermarking and uploading are the host's job.
- `PhotoCaptureStrings` has English defaults; the `strings` callback runs every time the camera
  opens, so it follows the host's current locale.
- Errors are logged through `package:logging` (`severe` with error and stack trace); the host's
  root logger decides what reaches Sentry.
- The camera removes a photo the user deletes in it from disk.
- `onPhotoCaptured` gets each frame's path right after the shutter, before processing (the
  processed photo keeps that path). A frame that fails to process is deleted by the camera, with
  the `<path>.resized.jpg` and `<path>.processing` files its processing writes next to it, and so
  is a frame still being taken or processed when the camera page is closed without "Done". A host
  that must not leave full-size frames behind after an app kill records the paths there, drops
  each one once `onPhotosChanged` reports it (that photo is kept) or once it has copied the photo
  elsewhere, and deletes the rest, with those two files, on the next start.
- `PhotoProcessingServiceImpl(NativePhotoResizer())` is the pipeline `PhotoCapture` uses by
  default. It is public so a host app can check it on a device with the platform codec: the
  package has no example app to run integration tests in.

## Platform setup in the host app

- iOS: `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription` in `Info.plist`.
- Android: the `camera`, `image_picker` and `sensors_plus` plugin requirements.
- The host app should be portrait-locked: photos are turned upright from the orientation sensor
  (see `CameraGatewayImpl` and `DeviceOrientationTracker`).

## Develop

Flutter 3.47.6. `flutter analyze`, `flutter test`, `dart format` with page width 100. New code
needs at least 80% line coverage (`flutter test --coverage`).
