import 'dart:io';

import 'package:photo_capture/src/processing/jpeg_orientation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

const _dateTimeOriginalTag = 0x9003;

void main() {
  late Directory root;

  setUp(() async => root = await Directory.systemTemp.createTemp('jpeg_orientation_test'));

  tearDown(() => root.delete(recursive: true));

  /// A portrait frame with a red top half and a blue bottom half.
  Future<String> writeFrame({int? orientation = 1, String? date}) async {
    final frame = img.Image(width: 40, height: 80);
    img.fillRect(frame, x1: 0, y1: 0, x2: 40, y2: 40, color: img.ColorRgb8(255, 0, 0));
    img.fillRect(frame, x1: 0, y1: 40, x2: 40, y2: 80, color: img.ColorRgb8(0, 0, 255));
    if (orientation != null) frame.exif.imageIfd.orientation = orientation;
    if (date != null) frame.exif.exifIfd[_dateTimeOriginalTag] = date;
    final path = p.join(root.path, 'frame.jpg');
    await File(path).writeAsBytes(img.encodeJpg(frame, quality: 95));
    return path;
  }

  Future<img.Image> readUpright(String path) async =>
      img.bakeOrientation(img.decodeJpg(await File(path).readAsBytes())!);

  bool isRed(img.Pixel pixel) => pixel.r > 200 && pixel.b < 60;

  test('turns a frame clockwise through its EXIF orientation', () async {
    // Arrange
    final path = await writeFrame();

    // Act
    final isTurned = await turnJpegByExif(path, 90);

    // Assert
    final photo = await readUpright(path);
    expect(isTurned, isTrue);
    expect((photo.width, photo.height), (80, 40));
    // The top of the frame is now on the right.
    expect(isRed(photo.getPixel(70, 20)), isTrue);
    expect(isRed(photo.getPixel(10, 20)), isFalse);
  });

  test('turns a frame whose orientation is 0, as CameraX writes it', () async {
    // Arrange
    final path = await writeFrame(orientation: 0);

    // Act
    final isTurned = await turnJpegByExif(path, 270);

    // Assert
    final photo = await readUpright(path);
    expect(isTurned, isTrue);
    expect((photo.width, photo.height), (80, 40));
    // The top of the frame is now on the left.
    expect(isRed(photo.getPixel(10, 20)), isTrue);
  });

  test('stores the orientation as a SHORT where CameraX wrote a LONG', () async {
    // Arrange: retype the big-endian SHORT entry (tag 0112, type 3, count 1, value 0) as a LONG.
    final path = await writeFrame(orientation: 0);
    final bytes = await File(path).readAsBytes();
    const entry = [0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01];
    final at = _indexOf(bytes, entry);
    bytes[at + 3] = 4;
    await File(path).writeAsBytes(bytes);

    // Act
    final isTurned = await turnJpegByExif(path, 90);

    // Assert
    final after = await File(path).readAsBytes();
    expect(isTurned, isTrue);
    expect(after.sublist(at, at + 12), [...entry, 0x00, 0x06, 0x00, 0x00]);
  });

  test('adds the turn to the orientation the photo already has', () async {
    // Arrange: stored turned, upright after a 90° clockwise turn.
    final path = await writeFrame(orientation: 6);

    // Act
    await turnJpegByExif(path, 270);

    // Assert: back to the stored pixels.
    final photo = await readUpright(path);
    expect((photo.width, photo.height), (40, 80));
    expect(isRed(photo.getPixel(20, 10)), isTrue);
  });

  test('keeps the capture date', () async {
    // Arrange
    final path = await writeFrame(date: '2026:12:03 14:53:26');

    // Act
    await turnJpegByExif(path, 180);

    // Assert
    final photo = img.decodeJpg(await File(path).readAsBytes())!;
    expect(photo.exif.exifIfd[_dateTimeOriginalTag]?.toString(), '2026:12:03 14:53:26');
  });

  test('changes nothing but the orientation value', () async {
    // Arrange
    final path = await writeFrame(date: '2026:12:03 14:53:26');
    final before = await File(path).readAsBytes();

    // Act
    await turnJpegByExif(path, 90);

    // Assert
    final after = await File(path).readAsBytes();
    expect(after.length, before.length);
    final changed = [
      for (var i = 0; i < before.length; i++)
        if (before[i] != after[i]) i,
    ];
    expect(changed, hasLength(1));
  });

  test('leaves a photo without an orientation tag as it is', () async {
    // Arrange
    final path = await writeFrame(orientation: null);
    final before = await File(path).readAsBytes();

    // Act
    final isTurned = await turnJpegByExif(path, 90);

    // Assert
    expect(isTurned, isFalse);
    expect(await File(path).readAsBytes(), before);
  });

  test('leaves a mirrored photo as it is', () async {
    // Arrange
    final path = await writeFrame(orientation: 2);
    final before = await File(path).readAsBytes();

    // Act
    final isTurned = await turnJpegByExif(path, 90);

    // Assert
    expect(isTurned, isFalse);
    expect(await File(path).readAsBytes(), before);
  });

  test('leaves a file that is not a JPEG as it is', () async {
    // Arrange
    final path = p.join(root.path, 'broken.jpg');
    await File(path).writeAsString('not a photo');

    // Act
    final isTurned = await turnJpegByExif(path, 90);

    // Assert
    expect(isTurned, isFalse);
    expect(await File(path).readAsString(), 'not a photo');
  });
}

int _indexOf(List<int> bytes, List<int> pattern) {
  for (var i = 0; i + pattern.length <= bytes.length; i++) {
    var isMatch = true;
    for (var j = 0; j < pattern.length && isMatch; j++) {
      isMatch = bytes[i + j] == pattern[j];
    }
    if (isMatch) return i;
  }
  throw StateError('Pattern not found');
}
