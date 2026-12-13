import 'dart:typed_data';

import 'package:easy_image_viewer/easy_image_viewer.dart';
import 'package:photo_capture/src/viewer/photo_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 1×1 transparent PNG.
final _pixel = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

MultiImageProvider _photos(int count, {int initialIndex = 0}) => MultiImageProvider(
  List.generate(count, (_) => MemoryImage(_pixel)),
  initialIndex: initialIndex,
);

Future<void> _open(WidgetTester tester, EasyImageProvider images) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showPhotoViewer(context, images),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

int _currentPage(WidgetTester tester) =>
    tester.widget<PageView>(find.byType(PageView)).controller!.page!.round();

Finder _thumbnail(int index) => find.bySemanticsLabel('${index + 1}');

void main() {
  testWidgets('opens at the chosen photo', (tester) async {
    // Act
    await _open(tester, _photos(3, initialIndex: 2));

    // Assert
    expect(_currentPage(tester), 2);
  });

  testWidgets('a thumbnail shows its photo', (tester) async {
    // Arrange
    await _open(tester, _photos(3));

    // Act
    await tester.tap(_thumbnail(2));
    await tester.pumpAndSettle();

    // Assert
    expect(_currentPage(tester), 2);
  });

  testWidgets('the current photo is marked in the strip', (tester) async {
    // Arrange
    await _open(tester, _photos(3));

    // Act
    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();

    // Assert
    expect(tester.getSemantics(_thumbnail(1)), isSemantics(isSelected: true));
    expect(tester.getSemantics(_thumbnail(0)), isSemantics(isSelected: false));
  });

  testWidgets('a single photo has no strip', (tester) async {
    // Act
    await _open(tester, _photos(1));

    // Assert
    expect(_thumbnail(0), findsNothing);
  });

  testWidgets('the close button closes the viewer', (tester) async {
    // Arrange
    await _open(tester, _photos(2));

    // Act
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // Assert
    expect(find.byType(PhotoViewer), findsNothing);
  });

  for (final (direction, offset) in [
    ('up', const Offset(0, -500)),
    ('down', const Offset(0, 500)),
  ]) {
    testWidgets('a swipe $direction closes the viewer', (tester) async {
      // Arrange
      await _open(tester, _photos(2));

      // Act
      await tester.fling(find.byType(PageView), offset, 1500);
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(PhotoViewer), findsNothing);
    });
  }
}
