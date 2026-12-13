import 'dart:async';

import 'package:app_settings/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:photo_capture/src/photo_capture_strings.dart';
import 'package:photo_capture/src/camera/camera_capture_cubit.dart';
import 'package:photo_capture/src/camera/camera_capture_state.dart';
import 'package:photo_capture/src/camera/camera_gateway.dart';
import 'package:photo_capture/src/camera/widgets/camera_zoom_presets.dart';

/// The live preview, or what to do when there is none.
class CameraPreviewArea extends StatelessWidget {
  final CameraGateway camera;

  const CameraPreviewArea({super.key, required this.camera});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CameraCaptureCubit, CameraCaptureState>(
      buildWhen: (previous, current) => previous.status != current.status,
      builder: (context, state) => switch (state.status) {
        CameraCaptureStatus.ready => Center(child: _LivePreview(camera: camera)),
        CameraCaptureStatus.opening || CameraCaptureStatus.paused => const Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
        CameraCaptureStatus.accessDenied => _CameraMessage(
          message: PhotoCaptureStrings.of(context).permissionDenied,
          actionLabel: PhotoCaptureStrings.of(context).openSettings,
          onAction: AppSettings.openAppSettings,
        ),
        CameraCaptureStatus.failed => _CameraMessage(
          message: PhotoCaptureStrings.of(context).openFailed,
          actionLabel: PhotoCaptureStrings.of(context).retry,
          onAction: context.read<CameraCaptureCubit>().open,
        ),
      },
    );
  }
}

/// Preview with pinch to zoom and tap to focus.
class _LivePreview extends StatefulWidget {
  final CameraGateway camera;

  const _LivePreview({required this.camera});

  @override
  State<_LivePreview> createState() => _LivePreviewState();
}

class _LivePreviewState extends State<_LivePreview> {
  static const _focusMarkerSize = 64.0;

  double _zoomAtPinchStart = 1;
  Offset? _focusMarker;
  Timer? _hideFocusMarker;

  CameraCaptureCubit get _cubit => context.read<CameraCaptureCubit>();

  @override
  void dispose() {
    _hideFocusMarker?.cancel();
    super.dispose();
  }

  void _focus(TapUpDetails details) {
    final size = context.size;
    if (size == null || size.isEmpty) return;
    final position = details.localPosition;
    _cubit.focusAt(Offset(position.dx / size.width, position.dy / size.height));
    _hideFocusMarker?.cancel();
    _hideFocusMarker = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _focusMarker = null);
    });
    setState(() => _focusMarker = position);
  }

  @override
  Widget build(BuildContext context) {
    final marker = _focusMarker;
    return GestureDetector(
      onTapUp: _focus,
      onScaleStart: (_) => _zoomAtPinchStart = _cubit.state.zoom,
      onScaleUpdate: (details) {
        if (details.pointerCount < 2) return;
        _cubit.pinchZoom(_zoomAtPinchStart * details.scale);
      },
      onScaleEnd: (_) => _cubit.endPinch(),
      child: Stack(
        children: [
          // A lens switch releases the camera behind the preview: rebuild it on the new lens.
          BlocSelector<CameraCaptureCubit, CameraCaptureState, bool>(
            selector: (state) => state.isSwitchingLens,
            builder: (context, isSwitchingLens) =>
                isSwitchingLens ? const _SwitchingLens() : widget.camera.buildPreview(),
          ),
          if (marker != null)
            Positioned(
              left: marker.dx - _focusMarkerSize / 2,
              top: marker.dy - _focusMarkerSize / 2,
              child: const IgnorePointer(child: _FocusMarker(size: _focusMarkerSize)),
            ),
          const Positioned(top: 12, left: 0, right: 0, child: Center(child: _ZoomLabel())),
          const Positioned(
            bottom: 12,
            left: 0,
            right: 0,
            child: Center(child: CameraZoomPresets()),
          ),
        ],
      ),
    );
  }
}

/// Stands in for the preview while the camera moves to another lens.
class _SwitchingLens extends StatelessWidget {
  const _SwitchingLens();

  @override
  Widget build(BuildContext context) {
    return const AspectRatio(
      aspectRatio: 3 / 4,
      child: ColoredBox(
        color: Colors.black,
        child: Center(child: CircularProgressIndicator(color: Colors.white)),
      ),
    );
  }
}

class _FocusMarker extends StatelessWidget {
  final double size;

  const _FocusMarker({required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        border: Border.all(color: Colors.yellow, width: 2),
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }
}

/// Current zoom away from 1x, for cameras without zoom shortcuts.
class _ZoomLabel extends StatelessWidget {
  const _ZoomLabel();

  @override
  Widget build(BuildContext context) {
    // With zoom shortcuts the highlighted one shows the zoom instead.
    return BlocSelector<CameraCaptureCubit, CameraCaptureState, double?>(
      selector: (state) => state.zoomPresets.isEmpty ? state.zoom : null,
      builder: (context, zoom) {
        if (zoom == null || (zoom - 1).abs() <= 0.05) return const SizedBox.shrink();
        return DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Text(
              formatZoom(zoom),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        );
      },
    );
  }
}

class _CameraMessage extends StatelessWidget {
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  const _CameraMessage({
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.no_photography_outlined, color: Colors.white, size: 48),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}
