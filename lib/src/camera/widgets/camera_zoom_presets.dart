import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:photo_capture/src/camera/camera_capture_cubit.dart';
import 'package:photo_capture/src/camera/camera_capture_state.dart';
import 'package:photo_capture/src/camera/widgets/camera_upright.dart';

/// Zoom shortcuts in a pill over the preview, as in the system camera. The shortcut the current
/// zoom belongs to is highlighted and shows the exact zoom.
class CameraZoomPresets extends StatelessWidget {
  const CameraZoomPresets({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CameraCaptureCubit, CameraCaptureState>(
      buildWhen: (previous, current) =>
          previous.zoom != current.zoom ||
          previous.minZoom != current.minZoom ||
          previous.maxZoom != current.maxZoom,
      builder: (context, state) {
        final presets = state.zoomPresets;
        if (presets.isEmpty) return const SizedBox.shrink();
        final selected = state.selectedZoomPreset;
        return DecoratedBox(
          decoration: const ShapeDecoration(color: Colors.black38, shape: StadiumBorder()),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (index, preset) in presets.indexed)
                  _ZoomPresetButton(
                    preset: preset,
                    label: index == selected ? formatZoom(state.zoom) : _shortLabel(preset),
                    isSelected: index == selected,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// `0.5`, `1`, `2`: the system camera drops the `x` on shortcuts that aren't in use.
  static String _shortLabel(double preset) {
    final label = formatZoom(preset);
    return label.substring(0, label.length - 1);
  }
}

class _ZoomPresetButton extends StatelessWidget {
  static const _size = 40.0;

  final double preset;
  final String label;
  final bool isSelected;

  const _ZoomPresetButton({required this.preset, required this.label, required this.isSelected});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Semantics(
        button: true,
        selected: isSelected,
        label: formatZoom(preset),
        excludeSemantics: true,
        child: InkResponse(
          onTap: () => context.read<CameraCaptureCubit>().setZoom(preset),
          radius: _size / 2,
          child: Container(
            width: _size,
            height: _size,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
            child: CameraUpright(
              child: Text(
                label,
                style: TextStyle(
                  color: isSelected ? Colors.yellow : Colors.white,
                  fontSize: isSelected ? 13 : 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
