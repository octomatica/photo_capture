import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:photo_capture/photo_capture.dart';

void main() {
  late Directory directory;

  setUp(() => directory = Directory.systemTemp.createTempSync('photo_capture_viewer'));
  tearDown(() => directory.deleteSync(recursive: true));

  File writePhoto(String name, {required int width, required int height}) {
    final file = File('${directory.path}/$name');
    file.writeAsBytesSync(img.encodeJpg(img.Image(width: width, height: height)));
    return file;
  }

  testWidgets('shows the size and file size of the photo under it', (tester) async {
    // Arrange
    final file = writePhoto('a.jpg', width: 40, height: 30);
    final provider = CustomMultiImageProvider([FileImage(file)]);
    final bytes = file.lengthSync();

    // Act
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            provider.imageBuilder(context, 0);
            return provider.imageWidgetBuilder(context, 0);
          },
        ),
      ),
    );

    // Assert
    expect(find.text('40x30, $bytes B'), findsOneWidget);
  });

  testWidgets('shows no sizes for a photo that is not a file', (tester) async {
    // Arrange
    final provider = CustomMultiImageProvider([
      MemoryImage(img.encodePng(img.Image(width: 1, height: 1))),
    ]);

    // Act
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            provider.imageBuilder(context, 0);
            return provider.imageWidgetBuilder(context, 0);
          },
        ),
      ),
    );

    // Assert
    expect(find.textContaining(' B'), findsNothing);
  });
}
