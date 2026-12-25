import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/screens/photo_adjust_screen.dart';

/// A real PNG of [width] x [height]: left half red, right half blue.
Future<Uint8List> _twoColourPng(int width, int height) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(Rect.fromLTWH(0, 0, width / 2, height.toDouble()), Paint()..color = const Color(0xFFFF0000));
  canvas.drawRect(
    Rect.fromLTWH(width / 2, 0, width / 2, height.toDouble()),
    Paint()..color = const Color(0xFF0000FF),
  );
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

Future<ui.Image> _decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  return (await codec.getNextFrame()).image;
}

Future<Color> _pixel(ui.Image image, int x, int y) async {
  final data = await image.toByteData();
  final i = (y * image.width + x) * 4;
  final b = data!.buffer.asUint8List();
  return Color.fromARGB(b[i + 3], b[i], b[i + 1], b[i + 2]);
}

void main() {
  group('crop maths', () {
    test('the crop is the part of the photo inside the square frame', () {
      // Photo drawn at half size, moved 50 px left and 20 px up.
      final crop = photoCropRect(offset: const Offset(-50, -20), scale: 0.5, viewport: 300);
      expect(crop, const Rect.fromLTWH(100, 40, 600, 600));
    });

    test('the photo can never be dragged so far that an empty edge shows', () {
      const size = Size(800, 600);
      // At scale 0.5 the photo is 400 x 300 in a 300 frame.
      Offset clamp(Offset o) => clampPhotoOffset(o, imageSize: size, scale: 0.5, viewport: 300);
      expect(clamp(const Offset(40, 40)), Offset.zero); // too far right/down
      expect(clamp(const Offset(-500, -500)), const Offset(-100, 0)); // too far left/up
      expect(clamp(const Offset(-60, 0)), const Offset(-60, 0)); // allowed
    });
  });

  testWidgets('renders the framed part as a 512 px square', (tester) async {
    await tester.runAsync(() async {
      final image = await _decode(await _twoColourPng(200, 100));
      // Only the right half (blue) of the photo is in the frame.
      final png = await renderCroppedPhoto(image, const Rect.fromLTWH(100, 0, 100, 100));
      final out = await _decode(png);
      expect(out.width, profilePhotoSize);
      expect(out.height, profilePhotoSize);
      expect(await _pixel(out, 10, 256), const Color(0xFF0000FF));
      expect(await _pixel(out, 500, 256), const Color(0xFF0000FF));
    });
  });

  Future<Uint8List?> openAndUse(WidgetTester tester, Uint8List photo, Future<void> Function() adjust) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Uint8List? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () async => result = await adjustProfilePhoto(context, photo),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // Decoding the photo runs on the real clock.
    for (var i = 0; i < 20 && find.byKey(const Key('photo-adjust-use')).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(find.text('Adjust photo'), findsOneWidget);
    expect(find.text('Drag to move the photo. Pinch or use the slider to zoom.'), findsOneWidget);

    await adjust();
    await tester.tap(find.byKey(const Key('photo-adjust-use')));
    for (var i = 0; i < 40 && find.byType(PhotoAdjustScreen).evaluate().isNotEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('without moving it, the middle of the photo is saved', (tester) async {
    final photo = (await tester.runAsync(() => _twoColourPng(400, 200)))!;
    final png = await openAndUse(tester, photo, () async {});
    expect(png, isNotNull);
    await tester.runAsync(() async {
      final out = await _decode(png!);
      expect(out.width, profilePhotoSize);
      // Centred: red on the left of the circle, blue on the right.
      expect(await _pixel(out, 20, 256), const Color(0xFFFF0000));
      expect(await _pixel(out, 490, 256), const Color(0xFF0000FF));
    });
  });

  testWidgets('dragging the photo to the left frames its right (blue) side', (tester) async {
    final photo = (await tester.runAsync(() => _twoColourPng(400, 200)))!;
    final png = await openAndUse(tester, photo, () async {
      await tester.drag(find.byKey(const Key('photo-adjust-frame')), const Offset(-400, 0));
      await tester.pump();
    });
    await tester.runAsync(() async {
      final out = await _decode(png!);
      expect(await _pixel(out, 20, 256), const Color(0xFF0000FF));
      expect(await _pixel(out, 490, 256), const Color(0xFF0000FF));
    });
  });

  testWidgets('the zoom slider zooms in on the middle', (tester) async {
    final photo = (await tester.runAsync(() => _twoColourPng(400, 200)))!;
    final png = await openAndUse(tester, photo, () async {
      final slider = find.byKey(const Key('photo-adjust-zoom'));
      // Drag the slider all the way right (4x).
      await tester.drag(slider, const Offset(400, 0));
      await tester.pump();
    });
    await tester.runAsync(() async {
      final out = await _decode(png!);
      // Still red | blue around the centre line, now 4x bigger.
      expect(await _pixel(out, 200, 256), const Color(0xFFFF0000));
      expect(await _pixel(out, 312, 256), const Color(0xFF0000FF));
    });
  });

  testWidgets('Cancel returns nothing', (tester) async {
    final photo = (await tester.runAsync(() => _twoColourPng(100, 100)))!;
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Uint8List? result = Uint8List(1);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async => result = await adjustProfilePhoto(context, photo),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const Key('photo-adjust-cancel')));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.byType(PhotoAdjustScreen), findsNothing);
  });

  testWidgets('a file that is not a photo shows a message instead of crashing', (tester) async {
    await tester.pumpWidget(MaterialApp(home: PhotoAdjustScreen(bytes: Uint8List.fromList([1, 2, 3]))));
    for (var i = 0; i < 20 && find.textContaining("couldn't be opened").evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(find.text("This photo couldn't be opened. Please choose another one."), findsOneWidget);
    expect(find.byKey(const Key('photo-adjust-use')), findsNothing);
  });
}
