import 'dart:io';

import 'package:photo_capture/src/photo_capture_strings.dart';
import 'package:photo_capture/src/viewer/photo_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:photo_capture/src/viewer/custom_multi_image_provider.dart';
import 'package:photo_capture/src/camera/camera_capture_cubit.dart';
import 'package:photo_capture/src/camera/camera_capture_state.dart';

/// Photos taken in this session, newest last, with tiles for those still being processed.
class CameraThumbnailStrip extends StatelessWidget {
  static const _height = 88.0;

  const CameraThumbnailStrip({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _height,
      child: BlocBuilder<CameraCaptureCubit, CameraCaptureState>(
        buildWhen: (previous, current) =>
            previous.photos != current.photos ||
            previous.processingCount != current.processingCount,
        builder: (context, state) {
          final photos = state.photos;
          return ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            itemCount: photos.length + state.processingCount,
            itemBuilder: (context, index) => index < photos.length
                ? _PhotoThumbnail(photos: photos, index: index)
                : const _ProcessingThumbnail(),
          );
        },
      ),
    );
  }
}

class _PhotoThumbnail extends StatelessWidget {
  final List<String> photos;
  final int index;

  const _PhotoThumbnail({required this.photos, required this.index});

  void _open(BuildContext context) => showPhotoViewer(
    context,
    CustomMultiImageProvider(
      photos.map((path) => FileImage(File(path))).toList(),
      initialIndex: index,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final path = photos[index];
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          GestureDetector(
            onTap: () => _open(context),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.file(
                File(path),
                width: 60,
                height: 80,
                fit: BoxFit.cover,
                cacheWidth: 180,
              ),
            ),
          ),
          Positioned(
            top: -6,
            right: -6,
            child: IconButton(
              tooltip: PhotoCaptureStrings.of(context).deletePhoto,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.cancel, color: Colors.white, size: 20),
              onPressed: () => context.read<CameraCaptureCubit>().remove(path),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProcessingThumbnail extends StatelessWidget {
  const _ProcessingThumbnail();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: SizedBox(
        width: 60,
        height: 80,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white12,
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Center(
            child: SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}
