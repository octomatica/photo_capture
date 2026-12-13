import 'package:photo_capture/src/photo_capture_strings.dart';
import 'package:photo_capture/src/test_id.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:photo_capture/src/camera/camera_capture_cubit.dart';
import 'package:photo_capture/src/camera/camera_capture_state.dart';
import 'package:photo_capture/src/camera/camera_gateway.dart';
import 'package:photo_capture/src/camera/widgets/camera_upright.dart';

/// Flash, shutter and "Done". Icons turn with the phone, the bar itself stays put.
class CameraControlsBar extends StatelessWidget {
  final int minCount;
  final bool isFinishing;
  final VoidCallback onDone;

  const CameraControlsBar({
    super.key,
    required this.minCount,
    required this.isFinishing,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
      child: Row(
        children: [
          const Expanded(child: Center(child: _FlashButton())),
          const _ShutterButton(),
          Expanded(
            child: Center(
              child: _DoneButton(minCount: minCount, isFinishing: isFinishing, onDone: onDone),
            ),
          ),
        ],
      ),
    );
  }
}

class _FlashButton extends StatelessWidget {
  const _FlashButton();

  @override
  Widget build(BuildContext context) {
    return BlocSelector<CameraCaptureCubit, CameraCaptureState, CameraFlash>(
      selector: (state) => state.flash,
      builder: (context, flash) => IconButton(
        tooltip: PhotoCaptureStrings.of(context).flash,
        onPressed: context.read<CameraCaptureCubit>().cycleFlash,
        icon: CameraUpright(
          child: Icon(
            switch (flash) {
              CameraFlash.off => Icons.flash_off,
              CameraFlash.auto => Icons.flash_auto,
              CameraFlash.on => Icons.flash_on,
              CameraFlash.torch => Icons.flashlight_on,
            },
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class _ShutterButton extends StatelessWidget {
  static const _size = 72.0;

  const _ShutterButton();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CameraCaptureCubit, CameraCaptureState>(
      buildWhen: (previous, current) => previous.canCapture != current.canCapture,
      builder: (context, state) => TestId(
        'camera_shutter_button',
        child: Semantics(
          button: true,
          label: PhotoCaptureStrings.of(context).takePhoto,
          child: GestureDetector(
            onTap: state.canCapture ? context.read<CameraCaptureCubit>().capture : null,
            child: Container(
              width: _size,
              height: _size,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 4),
              ),
              child: state.isCapturing
                  ? const CircularProgressIndicator(color: Colors.white, strokeWidth: 3)
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: state.canCapture ? Colors.white : Colors.white38,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DoneButton extends StatelessWidget {
  final int minCount;
  final bool isFinishing;
  final VoidCallback onDone;

  const _DoneButton({required this.minCount, required this.isFinishing, required this.onDone});

  @override
  Widget build(BuildContext context) {
    return BlocSelector<CameraCaptureCubit, CameraCaptureState, int>(
      selector: (state) => state.takenCount,
      builder: (context, taken) {
        final count = minCount > 0 ? '$taken/$minCount' : '$taken';
        final isEnough = taken >= minCount;
        return TestId(
          'camera_done_button',
          child: FilledButton(
            onPressed: isFinishing ? null : onDone,
            child: isFinishing
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(PhotoCaptureStrings.of(context).done),
                      const SizedBox(width: 6),
                      Text(
                        count,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isEnough ? null : Theme.of(context).colorScheme.errorContainer,
                        ),
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}
