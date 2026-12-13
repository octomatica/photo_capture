import 'package:equatable/equatable.dart';

import 'photo_size_limit.dart';

/// How photos are stored: the size they are shrunk to and the JPEG quality they are encoded at.
class PhotoCaptureSettings extends Equatable {
  /// 1920×1080 by long and short side.
  static const defaultSizeLimit = PhotoSizeLimit(longSide: 1920, shortSide: 1080);

  static const defaultQuality = 60;

  final PhotoSizeLimit sizeLimit;

  /// JPEG quality, 0–100.
  final int quality;

  const PhotoCaptureSettings({this.sizeLimit = defaultSizeLimit, this.quality = defaultQuality})
    : assert(quality >= 0 && quality <= 100);

  @override
  List<Object?> get props => [sizeLimit, quality];
}
