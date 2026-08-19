import 'package:nutrix/services/auth_service.dart';
import 'package:nutrix/services/google_auth_service.dart';

/// Fake [GoogleAuthService] for widget tests — the real one needs a
/// platform channel `flutter test` doesn't provide.
class FakeGoogleAuthService implements GoogleAuthService {
  FakeGoogleAuthService.returning(this._idToken) : _exception = null;
  FakeGoogleAuthService.cancelled() : _idToken = null, _exception = null;
  FakeGoogleAuthService.throwing(AuthException exception)
    : _idToken = null,
      _exception = exception;

  final String? _idToken;
  final AuthException? _exception;

  @override
  Future<String?> signIn() async {
    if (_exception != null) throw _exception;
    return _idToken;
  }
}
