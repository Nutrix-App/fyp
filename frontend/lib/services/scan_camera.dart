import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Why the live camera could not start on the Scan Food screen.
enum ScanCameraProblem {
  /// The user tapped "Don't allow" (or turned the camera off in Settings).
  permissionDenied,

  /// The device has no camera (some emulators, desktops).
  noCamera,

  /// Anything else (camera busy, plugin error).
  failed,
}

class ScanCameraException implements Exception {
  ScanCameraException(this.problem, [this.detail]);

  final ScanCameraProblem problem;
  final String? detail;

  @override
  String toString() => 'ScanCameraException($problem, $detail)';
}

/// The live camera behind the Scan Food screen. An interface so widget tests
/// can use a fake (the real plugin needs a platform channel).
abstract class ScanCamera {
  /// Opens the camera (back camera first) and starts the preview. Throws
  /// [ScanCameraException] when it can't.
  Future<void> start();

  /// True once [start] has finished and the preview is running.
  bool get isReady;

  /// More than one camera, so the Flip button can switch.
  bool get canFlip;

  /// The live picture, filling whatever box it is given (cropped, not
  /// stretched).
  Widget buildPreview();

  /// Turns the torch on or off. Throws when this camera has no flash.
  Future<void> setTorch(bool on);

  /// Takes a photo and returns its bytes (JPEG).
  Future<Uint8List> takePicture();

  /// Switches between the back and front camera.
  Future<void> flip();

  /// Closes the camera (app sent to the background, or screen closed).
  Future<void> close();
}

/// The real camera, from the `camera` package.
class PluginScanCamera implements ScanCamera {
  CameraController? _controller;
  List<CameraDescription> _cameras = const [];
  int _index = 0;

  @override
  bool get isReady => _controller?.value.isInitialized ?? false;

  @override
  bool get canFlip => _cameras.length > 1;

  @override
  Future<void> start() async {
    try {
      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
        final back = _cameras.indexWhere((c) => c.lensDirection == CameraLensDirection.back);
        _index = back >= 0 ? back : 0;
      }
    } on CameraException catch (e) {
      throw ScanCameraException(_problemOf(e), e.description);
    } catch (e) {
      throw ScanCameraException(ScanCameraProblem.failed, '$e');
    }
    if (_cameras.isEmpty) throw ScanCameraException(ScanCameraProblem.noCamera);
    await _open(_cameras[_index]);
  }

  Future<void> _open(CameraDescription description) async {
    await close();
    final controller = CameraController(
      description,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: kIsWeb ? null : ImageFormatGroup.jpeg,
    );
    try {
      await controller.initialize();
      // The flash only fires when the user turns the torch on.
      if (!kIsWeb) await controller.setFlashMode(FlashMode.off).catchError((_) {});
      _controller = controller;
    } on CameraException catch (e) {
      await controller.dispose();
      throw ScanCameraException(_problemOf(e), e.description);
    } catch (e) {
      await controller.dispose();
      throw ScanCameraException(ScanCameraProblem.failed, '$e');
    }
  }

  static ScanCameraProblem _problemOf(CameraException e) {
    final code = '${e.code} ${e.description ?? ''}'.toLowerCase();
    if (code.contains('denied') || code.contains('permission') || code.contains('restricted')) {
      return ScanCameraProblem.permissionDenied;
    }
    if (code.contains('notfound') || code.contains('no camera') || code.contains('nocamera')) {
      return ScanCameraProblem.noCamera;
    }
    return ScanCameraProblem.failed;
  }

  @override
  Widget buildPreview() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return const SizedBox.shrink();
    // The sensor reports a landscape ratio (e.g. 4:3); held upright the
    // picture is that ratio tall. Cover the screen, cropping the sides.
    final tall = controller.value.aspectRatio;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(width: 1000, height: 1000 * tall, child: CameraPreview(controller)),
      ),
    );
  }

  @override
  Future<void> setTorch(bool on) async {
    final controller = _controller;
    if (controller == null) return;
    if (kIsWeb) throw ScanCameraException(ScanCameraProblem.failed, 'no torch on web');
    await controller.setFlashMode(on ? FlashMode.torch : FlashMode.off);
  }

  @override
  Future<Uint8List> takePicture() async {
    final controller = _controller;
    if (controller == null) throw ScanCameraException(ScanCameraProblem.failed, 'camera not open');
    final file = await controller.takePicture();
    return file.readAsBytes();
  }

  @override
  Future<void> flip() async {
    if (!canFlip) return;
    _index = (_index + 1) % _cameras.length;
    await _open(_cameras[_index]);
  }

  @override
  Future<void> close() async {
    final controller = _controller;
    _controller = null;
    await controller?.dispose();
  }
}
