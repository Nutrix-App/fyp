import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:google_sign_in/google_sign_in.dart';

import '../config/api_config.dart';
import 'auth_service.dart';

/// Wraps the `google_sign_in` package's interactive sign-in flow, returning
/// just the ID token the backend needs — abstracted behind an interface so
/// widget tests can inject a fake instead of touching the real plugin
/// (which needs a platform channel `flutter test` doesn't provide).
abstract class GoogleAuthService {
  /// Runs the interactive Google sign-in flow. Returns the ID token to send
  /// to `POST /api/auth/google-signin`, or `null` if the user cancelled
  /// (not an error — no banner should show for that).
  Future<String?> signIn();
}

class RealGoogleAuthService implements GoogleAuthService {
  RealGoogleAuthService({GoogleSignIn? googleSignIn})
    : _googleSignIn =
          googleSignIn ??
          GoogleSignIn(
            scopes: const ['email'],
            // Same Web Client ID the backend verifies the ID token's `aud`
            // claim against — required on Android/iOS to get a usable
            // idToken back, not just an accessToken.
            serverClientId: ApiConfig.googleWebClientId,
            // The web plugin ignores serverClientId entirely and asserts
            // if `clientId` isn't set some other way — without this it
            // throws an uncaught AssertionError instead of failing
            // cleanly. Even with it set, `signIn()` on web still can't
            // produce an idToken (Google Identity Services SDK
            // limitation — see google_sign_in_web's README), so the
            // `idToken == null` check below is what actually surfaces
            // that as a normal, catchable error there.
            clientId: kIsWeb ? ApiConfig.googleWebClientId : null,
          );

  final GoogleSignIn _googleSignIn;

  @override
  Future<String?> signIn() async {
    final GoogleSignInAccount? account;
    try {
      account = await _googleSignIn.signIn();
    } on PlatformException catch (e) {
      throw AuthException(e.message ?? 'Google sign-in failed. Please try again.');
    } catch (e) {
      // Broad catch deliberately: on web in particular, misconfiguration
      // surfaces as an uncaught AssertionError rather than a
      // PlatformException — without this it leaves the button stuck
      // with no visible error at all instead of a normal, catchable one.
      throw AuthException('Google sign-in failed. Please try again.');
    }
    if (account == null) return null; // user cancelled

    final auth = await account.authentication;
    final idToken = auth.idToken;
    if (idToken == null) {
      throw const AuthException('Could not get a Google sign-in token. Please try again.');
    }
    return idToken;
  }
}
