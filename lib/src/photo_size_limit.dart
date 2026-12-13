import 'dart:math';

import 'package:equatable/equatable.dart';

/// Largest size a photo is stored at, by its long and short side so that portrait and landscape
/// photos are limited alike (a 1920×1080 limit keeps a portrait photo at 1080×1920).
class PhotoSizeLimit extends Equatable {
  final int longSide;
  final int shortSide;

  const PhotoSizeLimit({required this.longSide, required this.shortSide})
    : assert(longSide >= shortSide);

  /// Builds a limit from two sides given in any order, such as a `max_width`/`max_height` pair.
  factory PhotoSizeLimit.fromSides(num first, num second) => PhotoSizeLimit(
    longSide: max(first, second).round(),
    shortSide: min(first, second).round(),
  );

  @override
  List<Object?> get props => [longSide, shortSide];
}
