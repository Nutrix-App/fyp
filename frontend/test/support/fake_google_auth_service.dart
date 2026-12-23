import 'package:nutrix/services/auth_service.dart';
import 'package:nutrix/services/google_auth_service.dart';

/// Fake [GoogleAuthService] for widget tests — the real one needs a
/// platform channel `flutter test` doesn't provide.
class FakeGoogleAuthService implements GoogleAuthService {
  /// Android/iOS style: Google gives an ID token.
  FakeGoogleAuthService.returning(String idToken)
    : _credential = GoogleCredential(idToken: idToken),
      _exception = null;

  /// Web style: a browser only gets an access token.
  FakeGoogleAuthService.returningAccessToken(String accessToken)
    : _credential = GoogleCredential(accessToken: accessToken),
      _exception = null;

  FakeGoogleAuthService.cancelled() : _credential = null, _exception = null;

  FakeGoogleAuthService.throwing(AuthException exception) : _credential = null, _exception = exception;

  final GoogleCredential? _credential;
  final AuthException? _exception;

  /// How many times [signIn] ran.
  int signInCalls = 0;

  @override
  Future<GoogleCredential?> signIn() async {
    signInCalls++;
    if (_exception != null) throw _exception;
    return _credential;
  }
}
