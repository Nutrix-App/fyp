import 'package:flutter/widgets.dart';
import 'package:google_sign_in_web/web_only.dart' as gsi;

/// Web builds: Google's own "Sign in with Google" button. Tapping it gives an
/// ID token (through `GoogleSignIn.onCurrentUserChanged`), which the plain
/// `signIn()` popup can't do on web.
Widget buildGoogleWebButton({required bool dark, required bool signup}) {
  return gsi.renderButton(
    configuration: gsi.GSIButtonConfiguration(
      type: gsi.GSIButtonType.standard,
      theme: dark ? gsi.GSIButtonTheme.filledBlack : gsi.GSIButtonTheme.outline,
      size: gsi.GSIButtonSize.large,
      text: signup ? gsi.GSIButtonText.signupWith : gsi.GSIButtonText.signinWith,
      shape: gsi.GSIButtonShape.pill,
      logoAlignment: gsi.GSIButtonLogoAlignment.left,
      // 200 is Google's own minimum. A wider one is cut off inside the sign-up
      // card on a narrow window (the card is only ~250 px wide on a phone).
      minimumWidth: 200,
    ),
  );
}
