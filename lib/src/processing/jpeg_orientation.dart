import 'dart:io';
import 'dart:typed_data';

/// Clockwise turn that makes a photo upright, for each EXIF orientation without mirroring.
/// CameraX writes 0 ("undefined") on frames it delivers upright.
const _degreesByOrientation = {0: 0, 1: 0, 6: 90, 3: 180, 8: 270};

const _orientationByDegrees = {0: 1, 90: 6, 180: 3, 270: 8};

/// Turns the JPEG at [path] by [clockwiseDegrees] (a multiple of 90) by overwriting the value
/// of its EXIF orientation tag in place; nothing else in the file changes and the pixels are
/// not decoded. A codec that honours the tag then draws the photo turned.
///
/// The EXIF block is deliberately not rewritten with `package:image`: its writer drops the
/// sub-directories it does not know and leaves their offsets dangling, after which Android's
/// `ExifInterface` no longer reads the orientation.
///
/// The tag is always left as a SHORT, the type the EXIF standard gives it. CameraX stores it as
/// a LONG, which `ExifInterface` skips as malformed, so the codec would not turn the photo.
///
/// Returns false, leaving the file as it was, when it is not a JPEG, has no EXIF orientation
/// tag, or the orientation is mirrored.
Future<bool> turnJpegByExif(String path, int clockwiseDegrees) async {
  final file = await File(path).open(mode: FileMode.append);
  try {
    final tag = await _findOrientation(file);
    final current = _degreesByOrientation[tag?.value];
    if (tag == null || current == null) return false;
    final orientation = _orientationByDegrees[(current + clockwiseDegrees) % 360];
    if (orientation == null) return false;
    await file.setPosition(tag.position);
    await file.writeFrom(tag.encode(orientation));
    return true;
  } finally {
    await file.close();
  }
}

const _markerPrefix = 0xFF;
const _startOfImage = 0xD8;
const _app1 = 0xE1;
const _startOfScan = 0xDA;
const _exifSignature = [0x45, 0x78, 0x69, 0x66, 0x00, 0x00];
const _orientationTag = 0x0112;
const _shortType = 3;
const _longType = 4;
const _entrySize = 12;

/// Where the orientation value sits in the file and how it is stored.
class _OrientationTag {
  const _OrientationTag({
    required this.position,
    required this.value,
    required this.endian,
  });

  /// Offset in the file of the entry's type field; its count and value follow.
  final int position;
  final int value;
  final Endian endian;

  /// The entry's type, count and value for [orientation] stored as one SHORT.
  Uint8List encode(int orientation) {
    final data = ByteData(10)
      ..setUint16(0, _shortType, endian)
      ..setUint32(2, 1, endian)
      ..setUint16(6, orientation, endian);
    return data.buffer.asUint8List();
  }
}

/// Walks the segments before the image data and reads the orientation from the EXIF one.
Future<_OrientationTag?> _findOrientation(RandomAccessFile file) async {
  await file.setPosition(0);
  final start = await file.read(2);
  if (start.length < 2 || start[0] != _markerPrefix || start[1] != _startOfImage) return null;
  while (true) {
    final header = await file.read(4);
    if (header.length < 4 || header[0] != _markerPrefix || header[1] == _startOfScan) return null;
    final length = ByteData.sublistView(header).getUint16(2);
    if (length < 2) return null;
    final bodyPosition = await file.position();
    if (header[1] == _app1) {
      final tag = _readOrientation(await file.read(length - 2), bodyPosition);
      if (tag != null) return tag;
    }
    await file.setPosition(bodyPosition + length - 2);
  }
}

/// Reads the orientation entry of the first image directory of an EXIF segment [body] that
/// starts at [bodyPosition] in the file. Null when the segment is not EXIF or has no such entry.
_OrientationTag? _readOrientation(Uint8List body, int bodyPosition) {
  const tiffStart = 6;
  if (body.length < tiffStart + 8) return null;
  for (var i = 0; i < _exifSignature.length; i++) {
    if (body[i] != _exifSignature[i]) return null;
  }
  final tiff = ByteData.sublistView(body, tiffStart);
  final endian = switch (tiff.getUint16(0)) {
    0x4949 => Endian.little,
    0x4D4D => Endian.big,
    _ => null,
  };
  if (endian == null) return null;
  final directory = tiff.getUint32(4, endian);
  if (directory + 2 > tiff.lengthInBytes) return null;
  final count = tiff.getUint16(directory, endian);
  for (var i = 0; i < count; i++) {
    final entry = directory + 2 + i * _entrySize;
    if (entry + _entrySize > tiff.lengthInBytes) return null;
    if (tiff.getUint16(entry, endian) != _orientationTag) continue;
    final type = tiff.getUint16(entry + 2, endian);
    if (type != _shortType && type != _longType) return null;
    return _OrientationTag(
      position: bodyPosition + tiffStart + entry + 2,
      value: type == _longType
          ? tiff.getUint32(entry + 8, endian)
          : tiff.getUint16(entry + 8, endian),
      endian: endian,
    );
  }
  return null;
}
