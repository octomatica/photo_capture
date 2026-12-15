import 'dart:async';
import 'dart:io';

import 'package:photo_capture/src/processing/photo_resizer.dart';
import 'package:photo_capture/src/photo_size_limit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

typedef _Call = ({
  String path,
  String target,
  int minWidth,
  int minHeight,
  int quality,
  int inSampleSize,
});

/// Records each call and lets the test decide when and how it completes.
class _FakeCodec {
  final calls = <_Call>[];
  final pending = <Completer<Object?>>[];
  var active = 0;
  var maxActive = 0;

  Future<Object?> call(
    String path,
    String targetPath, {
    required int minWidth,
    required int minHeight,
    required int quality,
    required int inSampleSize,
  }) async {
    calls.add((
      path: path,
      target: targetPath,
      minWidth: minWidth,
      minHeight: minHeight,
      quality: quality,
      inSampleSize: inSampleSize,
    ));
    active++;
    maxActive = active > maxActive ? active : maxActive;
    final completer = Completer<Object?>();
    pending.add(completer);
    try {
      return await completer.future;
    } finally {
      active--;
    }
  }
}

const _fullSensor = (width: 6048, height: 8064);
const _limit = PhotoSizeLimit(longSide: 2560, shortSide: 1440);

void main() {
  late Directory root;
  late _FakeCodec codec;
  late ({int width, int height})? photoSize;
  late NativePhotoResizer resizer;
  late List<int> turns;
  late bool canTurn;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('photo_resizer_test');
    codec = _FakeCodec();
    photoSize = _fullSensor;
    turns = [];
    canTurn = true;
    resizer = NativePhotoResizer.withCodec(
      codec.call,
      (_) async => photoSize,
      (_, degrees) async {
        turns.add(degrees);
        return canTurn;
      },
      isIOS: false,
    );
  });

  tearDown(() => root.delete(recursive: true));

  Future<String> writePhoto(String name, String content) async {
    final path = p.join(root.path, name);
    await File(path).writeAsString(content);
    return path;
  }

  // A failed resize deletes its partial file with real file I/O, which
  // pumpEventQueue does not wait for.
  Future<void> waitForCalls(int count) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (codec.calls.length < count && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<bool> resize(String path, {int clockwiseDegrees = 0}) =>
      resizer.resize(path, limit: _limit, clockwiseDegrees: clockwiseDegrees, quality: 60);

  test('replaces the photo with the one the codec wrote', () async {
    // Arrange
    final path = await writePhoto('photo.jpg', 'full size');

    // Act
    final done = resize(path, clockwiseDegrees: 90);
    await pumpEventQueue();
    await File(codec.calls.single.target).writeAsString('resized');
    codec.pending.single.complete(Object());
    final isResized = await done;

    // Assert
    final call = codec.calls.single;
    expect(isResized, isTrue);
    expect((call.minWidth, call.minHeight), (1440, 1440));
    expect((call.quality, call.inSampleSize), (60, 4));
    expect(turns, [90]);
    expect(await File(path).readAsString(), 'resized');
    expect(await File(call.target).exists(), isFalse);
  });

  test('re-encodes a photo already within the limit without scaling it', () async {
    // Arrange
    photoSize = (width: 1920, height: 1440);
    final path = await writePhoto('photo.jpg', 'small');

    // Act
    final done = resize(path);
    await pumpEventQueue();
    await File(codec.calls.single.target).writeAsString('re-encoded');
    codec.pending.single.complete(Object());
    await done;

    // Assert
    final call = codec.calls.single;
    expect((call.minWidth, call.minHeight, call.inSampleSize), (1440, 1440, 1));
    expect(await File(path).readAsString(), 're-encoded');
  });

  test('leaves a file that is not a JPEG untouched', () async {
    // Arrange
    photoSize = null;
    final path = await writePhoto('photo.jpg', 'not a photo');

    // Act
    final isResized = await resize(path);

    // Assert
    expect(isResized, isFalse);
    expect(codec.calls, isEmpty);
    expect(await File(path).readAsString(), 'not a photo');
  });

  test('keeps the photo and removes the partial file when the codec fails', () async {
    // Arrange
    final path = await writePhoto('photo.jpg', 'full size');

    // Act
    final done = resize(path);
    await pumpEventQueue();
    await File(codec.calls.single.target).writeAsString('half written');
    codec.pending.single.completeError(StateError('codec failed'));
    final isResized = await done;

    // Assert
    expect(isResized, isFalse);
    expect(await File(path).readAsString(), 'full size');
    expect(await File(codec.calls.single.target).exists(), isFalse);
  });

  test('does not touch the EXIF of a photo that needs no turn', () async {
    // Arrange
    final path = await writePhoto('photo.jpg', 'full size');

    // Act
    final done = resize(path);
    await pumpEventQueue();
    codec.pending.single.complete(Object());
    await File(codec.calls.single.target).writeAsString('resized');
    await done;

    // Assert
    expect(turns, isEmpty);
  });

  test('leaves the photo to the caller when it cannot be turned', () async {
    // Arrange
    canTurn = false;
    final path = await writePhoto('photo.jpg', 'full size');

    // Act
    final isResized = await resize(path, clockwiseDegrees: 90);

    // Assert
    expect(isResized, isFalse);
    expect(codec.calls, isEmpty);
  });

  test('takes the turn back when the codec fails after it', () async {
    // Arrange
    final path = await writePhoto('photo.jpg', 'full size');

    // Act
    final done = resize(path, clockwiseDegrees: 90);
    await pumpEventQueue();
    codec.pending.single.completeError(StateError('codec failed'));
    final isResized = await done;

    // Assert
    expect(isResized, isFalse);
    expect(turns, [90, 270]);
  });

  test('keeps the photo when the codec returns no photo', () async {
    // Arrange
    final path = await writePhoto('photo.jpg', 'full size');

    // Act
    final done = resize(path);
    await pumpEventQueue();
    codec.pending.single.complete(null);
    final isResized = await done;

    // Assert
    expect(isResized, isFalse);
    expect(await File(path).readAsString(), 'full size');
  });

  test('keeps the photo when its size cannot be read', () async {
    // Arrange
    resizer = NativePhotoResizer.withCodec(
      codec.call,
      (_) async => throw const FileSystemException('gone'),
      (_, _) async => true,
      isIOS: false,
    );
    final path = await writePhoto('photo.jpg', 'full size');

    // Act
    final isResized = await resize(path);

    // Assert
    expect(isResized, isFalse);
    expect(codec.calls, isEmpty);
    expect(await File(path).readAsString(), 'full size');
  });

  test('handles one photo at a time, also after a failure', () async {
    // Arrange
    final first = await writePhoto('first.jpg', 'first');
    final second = await writePhoto('second.jpg', 'second');
    final third = await writePhoto('third.jpg', 'third');

    // Act
    final all = Future.wait([resize(first), resize(second), resize(third)]);
    for (var index = 0; index < 3; index++) {
      await waitForCalls(index + 1);
      expect(codec.calls, hasLength(index + 1));
      final completer = codec.pending[index];
      if (index == 0) {
        completer.completeError(StateError('codec failed'));
      } else {
        await File(codec.calls[index].target).writeAsString('resized');
        completer.complete(Object());
      }
    }
    final results = await all;

    // Assert
    expect(results, [false, true, true]);
    expect(codec.maxActive, 1);
    expect(codec.calls.map((call) => call.path), [first, second, third]);
  });
}
