import 'package:flutter_test/flutter_test.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('a new install follows the phone (no theme chosen)', () async {
    SharedPreferences.setMockInitialValues({});
    final provider = ProfileProvider();
    await provider.loadPersistedTheme();
    expect(provider.profile.darkTheme, isNull);
  });

  test('a choice saved by the old app is not used: the phone decides again', () async {
    SharedPreferences.setMockInitialValues({'nutrix_dark_theme': false});
    final provider = ProfileProvider();
    await provider.loadPersistedTheme();
    expect(provider.profile.darkTheme, isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('nutrix_dark_theme'), isFalse);
  });

  test('once the user picks a theme it is kept, also after sign-out reset', () async {
    SharedPreferences.setMockInitialValues({});
    final provider = ProfileProvider()..setDarkTheme(true);
    await Future<void>.delayed(Duration.zero);
    expect(provider.profile.darkTheme, isTrue);

    final reloaded = ProfileProvider();
    await reloaded.loadPersistedTheme();
    expect(reloaded.profile.darkTheme, isTrue);

    reloaded.reset();
    expect(reloaded.profile.darkTheme, isTrue);
  });
}
