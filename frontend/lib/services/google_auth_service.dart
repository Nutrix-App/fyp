import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import '../config/api_config.dart';
import 'auth_service.dart';

/// What Google gave back after a sign-in. Android/iOS get an [idToken]; a
/// browser can only get an [accessToken]. The backend accepts either.
class GoogleCredential {
  const GoogleCredential({this.idToken, this.accessToken});

  final String? idToken;
  final String? accessToken;
}

/// Wraps the `google_sign_in` package, returning just the token the backend
/// needs — abstracted behind an interface so widget tests can inject a fake
/// instead of touching the real plugin (which needs a platform channel
/// `flutter test` doesn't provide).
///
/// Every platform uses the app's own "Google" button, which calls [signIn].
/// (On web we used to show Google's own button instead. It is an iframe that
/// is cut off or vanishes on phones, so it was dropped.)
abstract class GoogleAuthService {
  /// Runs the interactive Google sign-in flow. Returns what to send to
  /// `POST /api/auth/google-signin`, or `null` if the user cancelled (not an
  /// error — no banner should show for that).
  Future<GoogleCredential?> signIn();
}

class RealGoogleAuthService implements GoogleAuthService {
  RealGoogleAuthService({GoogleSignIn? googleSignIn})
    : _googleSignIn =
          googleSignIn ??
          GoogleSignIn(
            scopes: const ['email'],
            // Android/iOS: the Web Client ID the backend verifies the ID
            // token's `aud` claim against — needed to get an idToken back.
            // The web plugin rejects serverClientId, so it's left out there.
            serverClientId: kIsWeb ? null : ApiConfig.googleWebClientId,
            // Web: the same Web Client ID, as the page's own client id — the
            // access token then belongs to it, which the backend checks.
            clientId: kIsWeb ? ApiConfig.googleWebClientId : null,
          );

  final GoogleSignIn _googleSignIn;

  /// What a browser asks Google for. `email` puts the address (and whether it
  /// is verified) in the token, which the backend reads.
  static const _webScopes = ['openid', 'email', 'profile'];

  @override
  Future<GoogleCredential?> signIn() => kIsWeb ? _signInOnWeb() : _signInOnPhone();

  /// Web: only the Google popup and its access token. The plugin's own
  /// `signIn()` also calls Google's People API afterwards to build a profile;
  /// that API isn't enabled for this project, so it failed right after the
  /// user had confirmed ("Google sign-in failed"). The backend gets the
  /// profile itself, so that call isn't needed.
  Future<GoogleCredential?> _signInOnWeb() async {
    try {
      final granted = await _googleSignIn.requestScopes(_webScopes);
      if (!granted) return null;
      final tokens = await GoogleSignInPlatform.instance.getTokens(email: '');
      final accessToken = tokens.accessToken;
      if (accessToken == null) {
        throw const AuthException('Could not get a Google sign-in token. Please try again.');
      }
      return GoogleCredential(accessToken: accessToken);
    } on AuthException {
      rethrow;
    } catch (e) {
      // The popup was closed: the user cancelled, not an error.
      if ('$e'.contains('popup_closed')) return null;
      debugPrint('Google sign-in (web) failed: $e');
      throw const AuthException('Google sign-in failed. Please try again.');
    }
  }

  Future<GoogleCredential?> _signInOnPhone() async {
    final GoogleSignInAccount? account;
    try {
      account = await _googleSignIn.signIn();
    } on PlatformException catch (e) {
      throw AuthException(e.message ?? 'Google sign-in failed. Please try again.');
    } catch (e) {
      // Broad catch deliberately: misconfiguration can surface as an
      // AssertionError rather than a PlatformException — without this the
      // button is left stuck with no visible error.
      debugPrint('Google sign-in failed: $e');
      throw const AuthException('Google sign-in failed. Please try again.');
    }
    if (account == null) return null; // user cancelled

    final idToken = (await account.authentication).idToken;
    if (idToken == null) {
      throw const AuthException('Could not get a Google sign-in token. Please try again.');
    }
    return GoogleCredential(idToken: idToken);
  }
}
