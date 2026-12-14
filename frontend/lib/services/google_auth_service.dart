import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart' show Widget;
import 'package:google_sign_in/google_sign_in.dart';

import '../config/api_config.dart';
import 'auth_service.dart';
import 'google_web_button_stub.dart'
    if (dart.library.js_interop) 'google_web_button_web.dart';

/// Wraps the `google_sign_in` package, returning just the ID token the
/// backend needs — abstracted behind an interface so widget tests can inject
/// a fake instead of touching the real plugin (which needs a platform channel
/// `flutter test` doesn't provide).
///
/// Two flows, because Google works differently on web:
/// - **Android/iOS**: our own "Google" button calls [signIn].
/// - **Web**: Google's own button ([webButton]) is shown instead; when the
///   user taps it, the ID token arrives on [webIdTokens]. (On web, [signIn]
///   can only give an access token, never an ID token.)
abstract class GoogleAuthService {
  /// Runs the interactive Google sign-in flow. Returns the ID token to send
  /// to `POST /api/auth/google-signin`, or `null` if the user cancelled
  /// (not an error — no banner should show for that).
  Future<String?> signIn();

  /// Web: Google's own sign-in button. `null` on other platforms, where the
  /// app's own button (calling [signIn]) is used.
  Widget? webButton({required bool dark, required bool signup});

  /// Web: an ID token each time the user signs in with [webButton]. Never
  /// emits on other platforms.
  Stream<String> get webIdTokens;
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
            // ID token from Google's button then carries the same `aud`.
            clientId: kIsWeb ? ApiConfig.googleWebClientId : null,
          );

  final GoogleSignIn _googleSignIn;

  /// One button widget per look, so rebuilding the screen doesn't re-create
  /// Google's button (an HTML element) every frame.
  final Map<String, Widget> _webButtons = {};

  @override
  Future<String?> signIn() async {
    final GoogleSignInAccount? account;
    try {
      account = await _googleSignIn.signIn();
    } on PlatformException catch (e) {
      throw AuthException(e.message ?? 'Google sign-in failed. Please try again.');
    } catch (e) {
      // Broad catch deliberately: misconfiguration can surface as an
      // AssertionError rather than a PlatformException — without this the
      // button is left stuck with no visible error.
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

  @override
  Widget? webButton({required bool dark, required bool signup}) {
    if (!kIsWeb) return null;
    return _webButtons.putIfAbsent(
      '$dark/$signup',
      () => buildGoogleWebButton(dark: dark, signup: signup),
    );
  }

  @override
  Stream<String> get webIdTokens {
    if (!kIsWeb) return const Stream.empty();
    return _googleSignIn.onCurrentUserChanged
        .where((account) => account != null)
        .asyncMap((account) async => (await account!.authentication).idToken)
        .where((idToken) => idToken != null)
        .cast<String>();
  }
}
