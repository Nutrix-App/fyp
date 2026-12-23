import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/utils/camera_errors.dart';

void main() {
  test('"Don\'t allow" on the camera says how to turn it back on', () {
    final msg = cameraErrorMessage(PlatformException(code: 'camera_access_denied'));
    expect(msg, contains('Camera access is turned off'));
    expect(msg, contains('Settings'));
  });

  test('"Don\'t allow" on photos says the same for photos', () {
    expect(cameraErrorMessage(PlatformException(code: 'photo_access_denied'), gallery: true), contains('Photo access'));
  });

  test('any other failure is a plain retry message, never the raw error', () {
    expect(cameraErrorMessage(StateError('boom')), 'Could not open the camera. Please try again.');
    expect(cameraErrorMessage(StateError('boom'), gallery: true), 'Could not open your photos. Please try again.');
  });
}
