import 'package:flutter/foundation.dart';

/// Central place for the backend base URL.
///
/// Set at build time, so the same code works on the home Wi-Fi and in the
/// deployed app:
///   flutter build apk --release --dart-define=API_BASE_URL=https://YOUR-APP.azurewebsites.net
/// Without it the app uses this machine's LAN address (a phone on the same
/// Wi-Fi), for development only. `10.0.2.2:5000` reaches it from the Android
/// emulator, `localhost:5000` from Chrome on the same computer.
class ApiConfig {
  const ApiConfig._();

  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://192.168.1.104:5000',
  );

  /// Only for trying a release build against the LAN server:
  /// --dart-define=ALLOW_HTTP=true. Never for an APK given to people.
  static const bool allowHttp = bool.fromEnvironment('ALLOW_HTTP');

  /// A release build must talk to the server over https: Flutter's network
  /// code doesn't apply Android's "no plain http" rule, so a forgotten
  /// API_BASE_URL would silently send passwords and tokens unencrypted.
  /// Called at startup (main.dart): such a build stops at once instead.
  static void checkReleaseUrl({String url = baseUrl, bool release = kReleaseMode, bool allow = allowHttp}) {
    if (release && !allow && !url.startsWith('https://')) {
      throw StateError(
        'This release build has no https server address ($url). '
        'Build it with --dart-define=API_BASE_URL=https://...',
      );
    }
  }

  // Google Cloud Console "Web application" OAuth client — passed as
  // google_sign_in's `serverClientId` on every platform (Android/iOS/web),
  // so the ID token's `aud` claim is always this value. The backend
  // verifies against the same ID (see backend/.env's GOOGLE_WEB_CLIENT_ID).
  static const String googleWebClientId =
      '878338227333-f0safgerdekv2mrta9fkrl1tqf1r0q9j.apps.googleusercontent.com';
}
