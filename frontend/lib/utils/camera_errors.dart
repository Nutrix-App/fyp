import 'package:flutter/services.dart';

/// The message to show when the camera or gallery could not be opened.
/// When the user tapped "Don't allow" on the phone's permission dialog,
/// image_picker reports `camera_access_denied` / `photo_access_denied`: say
/// how to turn it back on instead of showing the raw error.
String cameraErrorMessage(Object error, {bool gallery = false}) {
  final code = error is PlatformException ? error.code : '';
  if (code == 'camera_access_denied') {
    return "Camera access is turned off for NutriX. Allow it in your phone's Settings, then try again.";
  }
  if (code == 'photo_access_denied') {
    return "Photo access is turned off for NutriX. Allow it in your phone's Settings, then try again.";
  }
  return gallery ? 'Could not open your photos. Please try again.' : 'Could not open the camera. Please try again.';
}
