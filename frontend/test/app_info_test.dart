import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/config/app_info.dart';

void main() {
  test('appVersion matches the version in pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(r'^version:\s*(\S+)', multiLine: true).firstMatch(pubspec);
    expect(match, isNotNull);
    expect(appVersion, match!.group(1));
    expect(appVersionName, appVersion.split('+').first);
  });
}
