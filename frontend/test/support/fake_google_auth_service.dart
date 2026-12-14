import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:nutrix/services/auth_service.dart';
import 'package:nutrix/services/google_auth_service.dart';

/// Fake [GoogleAuthService] for widget tests — the real one needs a
/// platform channel `flutter test` doesn't provide.
///
/// The named constructors act like Android/iOS (our own button calls
/// [signIn]). [FakeGoogleAuthService.web] acts like Chrome: it shows a
/// stand-in for Google's own button, and the test plays a tap on it with
/// [emitWebIdToken] / [emitWebError].
class FakeGoogleAuthService implements GoogleAuthService {
  FakeGoogleAuthService.returning(this._idToken) : _exception = null, _isWeb = false;
  FakeGoogleAuthService.cancelled() : _idToken = null, _exception = null, _isWeb = false;
  FakeGoogleAuthService.throwing(AuthException exception)
    : _idToken = null,
      _exception = exception,
      _isWeb = false;
  FakeGoogleAuthService.web() : _idToken = null, _exception = null, _isWeb = true;

  static const webButtonKey = Key('fake-google-web-button');

  final String? _idToken;
  final AuthException? _exception;
  final bool _isWeb;
  final _webTokens = StreamController<String>.broadcast();

  /// How many times [signIn] ran (should stay 0 on web).
  int signInCalls = 0;

  /// The `signup` flag of the last [webButton] request.
  bool? lastWebButtonSignup;

  void emitWebIdToken(String idToken) => _webTokens.add(idToken);
  void emitWebError() => _webTokens.addError(Exception('Google button failed'));

  @override
  Future<String?> signIn() async {
    signInCalls++;
    if (_exception != null) throw _exception;
    return _idToken;
  }

  @override
  Widget? webButton({required bool dark, required bool signup}) {
    if (!_isWeb) return null;
    lastWebButtonSignup = signup;
    return const SizedBox(key: webButtonKey, height: 44);
  }

  @override
  Stream<String> get webIdTokens => _webTokens.stream;
}
