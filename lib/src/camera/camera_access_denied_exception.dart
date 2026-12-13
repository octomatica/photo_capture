/// The user denied, or the system restricted, access to the camera.
final class CameraAccessDeniedException implements Exception {
  const CameraAccessDeniedException();

  @override
  String toString() => 'CameraAccessDeniedException()';
}
