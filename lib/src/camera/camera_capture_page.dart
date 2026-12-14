import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:photo_capture/src/camera/camera_capture_cubit.dart';
import 'package:photo_capture/src/photo_capture_strings.dart';
import 'package:photo_capture/src/camera/camera_capture_state.dart';
import 'package:photo_capture/src/camera/camera_gateway.dart';
import 'package:photo_capture/src/camera/widgets/camera_controls_bar.dart';
import 'package:photo_capture/src/camera/widgets/camera_preview_area.dart';
import 'package:photo_capture/src/camera/widgets/camera_thumbnail_strip.dart';

/// Full-screen in-app camera. Takes photos in a series and returns their paths when the user taps
/// "Done" or goes back. Opened by `PhotoCapture.takePhotos`.
class CameraCapturePage extends StatefulWidget {
  final CameraCaptureCubit cubit;
  final CameraGateway camera;

  /// Photos the field needs at least, shown next to the count. 0 hides it.
  final int minCount;

  /// Called with all processed photos whenever one is added or removed, so the form can keep a
  /// draft even if the app is killed while the camera is open.
  final ValueChanged<List<String>>? onPhotosChanged;

  final PhotoCaptureStrings strings;

  const CameraCapturePage({
    super.key,
    required this.cubit,
    required this.camera,
    this.minCount = 0,
    this.onPhotosChanged,
    this.strings = const PhotoCaptureStrings(),
  });

  @override
  State<CameraCapturePage> createState() => _CameraCapturePageState();
}

class _CameraCapturePageState extends State<CameraCapturePage> with WidgetsBindingObserver {
  bool _isFinishing = false;

  CameraCaptureCubit get _cubit => widget.cubit;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cubit.open();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cubit.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive || AppLifecycleState.paused:
        _cubit.pause();
      case AppLifecycleState.resumed:
        _cubit.resume();
      case AppLifecycleState.detached || AppLifecycleState.hidden:
        break;
    }
  }

  Future<void> _finish() async {
    if (_isFinishing) return;
    setState(() => _isFinishing = true);
    final photos = await _cubit.finish();
    if (mounted) Navigator.of(context).pop(photos);
  }

  @override
  Widget build(BuildContext context) {
    return PhotoCaptureStringsScope(
      strings: widget.strings,
      child: BlocProvider.value(
        value: _cubit,
        child: MultiBlocListener(
          listeners: [
            BlocListener<CameraCaptureCubit, CameraCaptureState>(
              listenWhen: (previous, current) => previous.photos != current.photos,
              listener: (context, state) {
                widget.onPhotosChanged?.call(state.photos);
                final maxCount = _cubit.maxCount;
                if (maxCount != null && state.photos.length >= maxCount) _finish();
              },
            ),
            BlocListener<CameraCaptureCubit, CameraCaptureState>(
              listenWhen: (previous, current) =>
                  current.failedCaptureCount > previous.failedCaptureCount,
              listener: (context, state) => ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(widget.strings.captureFailed)),
              ),
            ),
          ],
          child: PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _finish();
            },
            child: Scaffold(
              backgroundColor: Colors.black,
              body: SafeArea(
                child: Column(
                  children: [
                    Expanded(child: CameraPreviewArea(camera: widget.camera)),
                    const CameraThumbnailStrip(),
                    CameraControlsBar(
                      minCount: widget.minCount,
                      isFinishing: _isFinishing,
                      onDone: _finish,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
