import 'package:easy_image_viewer/easy_image_viewer.dart';
import 'package:flutter/material.dart';
import 'package:image_size_getter/file_input.dart';
import 'package:image_size_getter/image_size_getter.dart';

class CustomMultiImageProvider extends MultiImageProvider {
  final _imageSizes = <(Size, int)>[];

  CustomMultiImageProvider(super.imageProviders, {super.initialIndex});

  @override
  ImageProvider imageBuilder(BuildContext context, int index) {
    final sizes = imageProviders
        .whereType<FileImage>()
        .map((imageProvider) => imageProvider.file)
        .map((file) {
          final input = FileInput(file);
          final imageSizeResult = ImageSizeGetter.getSizeResult(input);
          final imageSize = imageSizeResult.size;
          final fileSize = file.lengthSync();
          return (imageSize, fileSize);
        });
    _imageSizes.addAll(sizes);
    return super.imageBuilder(context, index);
  }

  @override
  Widget imageWidgetBuilder(BuildContext context, int index) {
    final child = super.imageWidgetBuilder(context, index);

    /// This call must be invoked after the imageWidgetBuilder()
    final sizes = _getSize(index);

    final String? sizesText;
    if (sizes != null) {
      final (imageSize, fileSize) = sizes;
      sizesText = '${imageSize.width}x${imageSize.height}, ${_humanFileSize(fileSize)}';
    } else {
      sizesText = null;
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        child,
        if (sizesText != null)
          Positioned(
            bottom: 20,
            child: Text(sizesText, style: const TextStyle(color: Colors.white70)),
          ),
      ],
    );
  }

  (Size, int)? _getSize(int index) {
    try {
      return _imageSizes[index];
    } on RangeError {
      // Do nothing
    }
    return null;
  }

  String _humanFileSize(int fileSize) {
    if (fileSize < 1024) {
      return '$fileSize B';
    }
    if (fileSize < 1024 * 1024) {
      return '${(fileSize / 1024).toStringAsFixed(2)} KB';
    }
    if (fileSize < 1024 * 1024 * 1024) {
      return '${(fileSize / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
    return '${(fileSize / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}
