/// How the phone was held when a photo was taken.
///
/// The app is portrait-locked, so the camera always delivers frames upright for a phone held in
/// portrait, whatever way the phone was actually turned. This tells how far to turn a frame to
/// make it upright.
enum CaptureOrientation {
  /// Held upright.
  portrait(0),

  /// Turned so its top edge points left (rotated 90° counter-clockwise).
  landscapeTopLeft(270),

  /// Held upside down.
  portraitUpsideDown(180),

  /// Turned so its top edge points right (rotated 90° clockwise).
  landscapeTopRight(90);

  /// Clockwise turn that makes a frame delivered in portrait upright.
  final int clockwiseDegrees;

  const CaptureOrientation(this.clockwiseDegrees);
}
