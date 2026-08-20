/// Central place for the backend base URL — change this one value when
/// deploying (or when running the backend on a different host/port, e.g.
/// `10.0.2.2` for the Android emulator talking to a host-machine backend).
class ApiConfig {
  const ApiConfig._();

  // Host machine's LAN IP (from `ipconfig`, Wi-Fi adapter) — needed for a
  // physical device on the same network to reach the backend; `localhost`
  // on-device would resolve to the device itself, not this machine.
  // Switch back to `localhost` for Chrome/web/desktop (same machine as
  // the backend), or `10.0.2.2` for the Android emulator.
  static const String baseUrl = 'http://192.168.1.107:5000';

  // ml_service (Python/FastAPI) base URL — POST /analyze is called
  // directly from the app, not proxied through the Node backend (see
  // CLAUDE.md's "Camera/Log Flow -> ml_service Connect" section for the
  // reasoning). Same host/LAN-IP caveat as [baseUrl] applies; ml_service
  // listens on its own port (8000), separate from the Node backend.
  static const String mlServiceBaseUrl = 'http://192.168.1.107:8000';

  // Google Cloud Console "Web application" OAuth client — passed as
  // google_sign_in's `serverClientId` on every platform (Android/iOS/web),
  // so the ID token's `aud` claim is always this value. The backend
  // verifies against the same ID (see backend/.env's GOOGLE_WEB_CLIENT_ID).
  static const String googleWebClientId =
      '878338227333-f0safgerdekv2mrta9fkrl1tqf1r0q9j.apps.googleusercontent.com';
}
