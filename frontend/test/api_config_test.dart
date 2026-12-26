import 'package:flutter_test/flutter_test.dart';
import 'package:nutrix/config/api_config.dart';

void main() {
  test('a release build needs an https server address', () {
    expect(
      () => ApiConfig.checkReleaseUrl(url: 'http://192.168.1.104:5000', release: true, allow: false),
      throwsStateError,
    );
    ApiConfig.checkReleaseUrl(url: 'https://nutrix.azurewebsites.net', release: true, allow: false);
  });

  test('debug builds and an explicit ALLOW_HTTP may use the LAN address', () {
    ApiConfig.checkReleaseUrl(url: 'http://192.168.1.104:5000', release: false, allow: false);
    ApiConfig.checkReleaseUrl(url: 'http://192.168.1.104:5000', release: true, allow: true);
  });

  test('without --dart-define the app uses the LAN address (development)', () {
    expect(ApiConfig.baseUrl, 'http://192.168.1.104:5000');
  });
}
