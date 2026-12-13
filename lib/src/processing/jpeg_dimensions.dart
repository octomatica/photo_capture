import 'dart:io';
import 'dart:typed_data';

/// Reads the pixel size of the JPEG at [path] from its frame header, without decoding the image.
/// The size is as stored, before any EXIF orientation. Returns null when the file is not a JPEG
/// or its header is cut short.
Future<({int width, int height})?> readJpegDimensions(String path) async {
  final file = await File(path).open();
  try {
    return await _readFrameSize(file);
  } finally {
    await file.close();
  }
}

const _markerPrefix = 0xFF;
const _startOfImage = 0xD8;

Future<({int width, int height})?> _readFrameSize(RandomAccessFile file) async {
  final start = await file.read(2);
  if (start.length < 2 || start[0] != _markerPrefix || start[1] != _startOfImage) return null;
  while (true) {
    final marker = await _nextMarker(file);
    if (marker == null) return null;
    if (_isStandalone(marker)) continue;
    final segment = await file.read(2);
    if (segment.length < 2) return null;
    final length = ByteData.sublistView(segment).getUint16(0);
    if (length < 2) return null;
    if (_isStartOfFrame(marker)) return _frameSize(await file.read(length - 2));
    await file.setPosition(await file.position() + length - 2);
  }
}

/// Reads past the 0xFF prefix (and any fill bytes) and returns the marker code.
Future<int?> _nextMarker(RandomAccessFile file) async {
  final prefix = await file.readByte();
  if (prefix != _markerPrefix) return null;
  var marker = await file.readByte();
  while (marker == _markerPrefix) {
    marker = await file.readByte();
  }
  return marker < 0 ? null : marker;
}

/// Markers without a length field: TEM and the restart markers.
bool _isStandalone(int marker) => marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7);

/// SOF0–SOF15, except DHT (C4), JPG (C8) and DAC (CC), which share the range.
bool _isStartOfFrame(int marker) =>
    marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC;

/// A frame header is precision (1 byte), height (2), width (2), then the components.
({int width, int height})? _frameSize(Uint8List header) {
  if (header.length < 5) return null;
  final data = ByteData.sublistView(header);
  return (width: data.getUint16(3), height: data.getUint16(1));
}
