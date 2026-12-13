import 'package:photo_capture/src/capture_orientation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:photo_capture/src/camera/camera_capture_cubit.dart';
import 'package:photo_capture/src/camera/camera_capture_state.dart';

/// Keeps [child] upright as the phone turns, while the camera UI itself stays portrait.
class CameraUpright extends StatelessWidget {
  final Widget child;

  const CameraUpright({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return BlocSelector<CameraCaptureCubit, CameraCaptureState, CaptureOrientation>(
      selector: (state) => state.orientation,
      builder: (context, orientation) => AnimatedRotation(
        turns: orientation.iconTurns,
        duration: const Duration(milliseconds: 250),
        child: child,
      ),
    );
  }
}

extension on CaptureOrientation {
  /// Turns that keep an on-screen icon upright for the way the phone is held.
  double get iconTurns => switch (this) {
    CaptureOrientation.portrait => 0,
    CaptureOrientation.landscapeTopLeft => 0.25,
    CaptureOrientation.portraitUpsideDown => 0.5,
    CaptureOrientation.landscapeTopRight => -0.25,
  };
}
