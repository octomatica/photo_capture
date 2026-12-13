import 'dart:io';

import 'package:photo_capture/src/processing/jpeg_dimensions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

void main() {
  late Directory root;

  setUp(() async => root = await Directory.systemTemp.createTemp('jpeg_dimensions_test'));

  tearDown(() => root.delete(recursive: true));

  Future<String> write(String name, List<int> bytes) async {
    final path = p.join(root.path, name);
    await File(path).writeAsBytes(bytes);
    return path;
  }

  test('reads the size of a JPEG', () async {
    // Arrange
    final path = await write('photo.jpg', img.encodeJpg(img.Image(width: 30, height: 40)));

    // Act
    final size = await readJpegDimensions(path);

    // Assert
    expect(size, (width: 30, height: 40));
  });

  test('reads the stored size past an EXIF segment, ignoring the orientation tag', () async {
    // Arrange
    final image = img.Image(width: 30, height: 40);
    image.exif.imageIfd.orientation = 6;
    image.exif.exifIfd[0x9003] = '2026:12:03 09:33:03';
    final path = await write('photo.jpg', img.encodeJpg(image));

    // Act
    final size = await readJpegDimensions(path);

    // Assert
    expect(size, (width: 30, height: 40));
  });

  test('returns null for a file that is not a JPEG', () async {
    // Arrange
    final path = await write('photo.png', img.encodePng(img.Image(width: 30, height: 40)));

    // Act
    final size = await readJpegDimensions(path);

    // Assert
    expect(size, isNull);
  });

  test('returns null for a JPEG cut short before its frame header', () async {
    // Arrange
    final bytes = img.encodeJpg(img.Image(width: 30, height: 40));
    final path = await write('cut.jpg', bytes.sublist(0, 20));

    // Act
    final size = await readJpegDimensions(path);

    // Assert
    expect(size, isNull);
  });
}
