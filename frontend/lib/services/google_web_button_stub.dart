import 'package:flutter/widgets.dart';

/// Non-web builds: Google's own web button doesn't exist here. Never called —
/// [RealGoogleAuthService.webButton] only builds it when `kIsWeb`.
Widget buildGoogleWebButton({required bool dark, required bool signup}) {
  throw UnsupportedError('The Google web button is only available on web.');
}
