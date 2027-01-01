import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import 'package:nutrix/services/auth_service.dart';
import 'package:nutrix/services/google_auth_service.dart';

/// Google's side of the web sign-in.
class _FakeGoogle extends GoogleSignInPlatform {
  _FakeGoogle({this.granted = true, this.token, this.error});

  final bool granted;
  final String? token;
  final String? error;

  @override
  Future<void> initWithParams(SignInInitParameters params) async {}

  @override
  Future<bool> requestScopes(List<String> scopes) async {
    if (error != null) throw error!;
    return granted;
  }

  @override
  Future<GoogleSignInTokenData> getTokens({required String email, bool? shouldRecoverAuth}) async =>
      GoogleSignInTokenData(accessToken: token);
}

void main() {
  final original = GoogleSignInPlatform.instance;
  tearDown(() => GoogleSignInPlatform.instance = original);

  Future<GoogleCredential?> signIn(_FakeGoogle google) {
    GoogleSignInPlatform.instance = google;
    return RealGoogleAuthService(onWeb: true).signIn();
  }

  Matcher fails(String text) =>
      throwsA(isA<AuthException>().having((e) => e.message, 'message', contains(text)));

  test('the token is used even when the scope names do not match', () async {
    final credential = await signIn(_FakeGoogle(granted: false, token: 'abc'));
    expect(credential?.accessToken, 'abc');
  });

  test('closing the Google window is a cancel, not an error', () async {
    expect(await signIn(_FakeGoogle(error: 'popup_closed')), isNull);
  });

  test('every other way it can fail says so', () async {
    await expectLater(signIn(_FakeGoogle()), fails('Could not get a Google sign-in token'));
    await expectLater(signIn(_FakeGoogle(error: 'popup_failed_to_open')), fails('blocked the Google window'));
    await expectLater(signIn(_FakeGoogle(error: 'access_denied')), fails('was not allowed'));
    await expectLater(signIn(_FakeGoogle(error: 'unknown')), fails('Google sign-in failed'));
  });
}
