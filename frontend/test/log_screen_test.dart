import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/screens/analyzing_screen.dart';
import 'package:nutrix/screens/log_screen.dart';
import 'package:nutrix/services/scan_camera.dart';

import 'support/fake_scan_camera.dart';
import 'support/tiny_image.dart';

void main() {
  Widget wrapPushed(LogScreen screen) => MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen)),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );

  Future<void> pumpAndOpen(WidgetTester tester, LogScreen screen) async {
    await tester.pumpWidget(wrapPushed(screen));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('the camera starts as soon as the screen opens', (tester) async {
    final camera = FakeScanCamera();
    await pumpAndOpen(tester, LogScreen(camera: camera));

    expect(camera.starts, 1);
    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
    expect(find.text('Scan Food'), findsOneWidget);
    expect(find.text('Center the dish inside the frame'), findsOneWidget);
    expect(find.text('Gallery'), findsOneWidget);
    expect(find.text('Flip'), findsOneWidget);
    expect(find.byKey(const Key('scan-shutter')), findsOneWidget);
    // No live AI detection overlay (dish label / kcal).
    expect(find.textContaining('kcal'), findsNothing);
  });

  testWidgets('the flash button turns the real torch on and off', (tester) async {
    final camera = FakeScanCamera();
    await pumpAndOpen(tester, LogScreen(camera: camera));

    await tester.tap(find.byKey(const Key('scan-flash')));
    await tester.pump();
    expect(camera.torch, isTrue);
    expect(find.byIcon(Icons.flash_on_rounded), findsWidgets);
    expect(find.text('Flash on'), findsOneWidget);

    await tester.pumpAndSettle(const Duration(seconds: 2));
    await tester.tap(find.byKey(const Key('scan-flash')));
    await tester.pump();
    expect(camera.torch, isFalse);
    expect(find.byIcon(Icons.flash_off_rounded), findsOneWidget);
  });

  testWidgets('a camera without a flash says so', (tester) async {
    final camera = FakeScanCamera(torchWorks: false);
    await pumpAndOpen(tester, LogScreen(camera: camera));

    await tester.tap(find.byKey(const Key('scan-flash')));
    await tester.pump();
    expect(find.text("Flash isn't available on this camera."), findsOneWidget);
  });

  testWidgets('the shutter takes a photo and opens Analyzing; the camera is freed meanwhile', (tester) async {
    final camera = FakeScanCamera();
    await pumpAndOpen(tester, LogScreen(camera: camera, mealType: 'lunch'));

    await tester.tap(find.byKey(const Key('scan-shutter')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(camera.pictures, 1);
    expect(camera.closes, 1);
    final analyzing = tester.widget<AnalyzingScreen>(find.byType(AnalyzingScreen));
    expect(analyzing.imageBytes, camera.photo);
    expect(analyzing.mealType, 'lunch');
  });

  testWidgets('Gallery picks a photo and opens Analyzing', (tester) async {
    final camera = FakeScanCamera();
    final picked = tinyPng;
    await pumpAndOpen(tester, LogScreen(camera: camera, pickFromGallery: () async => picked));

    await tester.tap(find.byKey(const Key('scan-gallery')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.widget<AnalyzingScreen>(find.byType(AnalyzingScreen)).imageBytes, picked);
  });

  testWidgets('backing out of the gallery brings the camera back', (tester) async {
    final camera = FakeScanCamera();
    await pumpAndOpen(tester, LogScreen(camera: camera, pickFromGallery: () async => null));

    await tester.tap(find.byKey(const Key('scan-gallery')));
    await tester.pumpAndSettle();

    expect(find.byType(AnalyzingScreen), findsNothing);
    expect(camera.isReady, isTrue);
    expect(camera.starts, 2);
    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
  });

  testWidgets('Flip switches the camera, and is off with only one camera', (tester) async {
    final camera = FakeScanCamera();
    await pumpAndOpen(tester, LogScreen(camera: camera));
    await tester.tap(find.byKey(const Key('scan-flip')));
    await tester.pumpAndSettle();
    expect(camera.flips, 1);

    final single = FakeScanCamera(cameras: 1);
    await tester.pumpWidget(const SizedBox());
    await pumpAndOpen(tester, LogScreen(camera: single));
    await tester.tap(find.byKey(const Key('scan-flip')));
    await tester.pumpAndSettle();
    expect(single.flips, 0);
  });

  testWidgets('camera permission off: a clear message, Try again and Gallery', (tester) async {
    final camera = FakeScanCamera(problem: ScanCameraProblem.permissionDenied);
    Uint8List? opened;
    await pumpAndOpen(
      tester,
      LogScreen(
        camera: camera,
        pickFromGallery: () async => opened = Uint8List.fromList([9]),
      ),
    );

    expect(find.textContaining('Camera access is turned off for NutriX'), findsOneWidget);
    expect(find.byKey(const Key('fake-preview')), findsNothing);

    camera.problem = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
    expect(opened, isNull);
  });

  testWidgets('no camera on the device: the gallery still works from the card', (tester) async {
    final picked = tinyPng;
    await pumpAndOpen(
      tester,
      LogScreen(
        camera: FakeScanCamera(problem: ScanCameraProblem.noCamera),
        pickFromGallery: () async => picked,
      ),
    );

    expect(find.textContaining('No camera was found'), findsOneWidget);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Gallery'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<AnalyzingScreen>(find.byType(AnalyzingScreen)).imageBytes, picked);
  });

  testWidgets('close button pops the screen and closes the camera', (tester) async {
    final camera = FakeScanCamera();
    await pumpAndOpen(tester, LogScreen(camera: camera));

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
    expect(camera.isReady, isFalse);
  });

  testWidgets('the app going to the background closes the camera; coming back reopens it', (tester) async {
    final camera = FakeScanCamera();
    await pumpAndOpen(tester, LogScreen(camera: camera));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(camera.isReady, isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(camera.isReady, isTrue);
  });
}
