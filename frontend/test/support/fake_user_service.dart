import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/services/user_service.dart';

/// A [UserService] backed by an in-memory "backend" — PUT /api/users/setup
/// persists into it, GET /api/users/me reflects whatever was last stored.
/// Mirrors real backend behavior (echo-then-read) so Setup->Home flows
/// stay consistent in tests without hardcoding response content that has
/// to be kept in sync with what each test happens to type in.
UserService fakeUserService({Map<String, dynamic>? initial, Duration delay = Duration.zero}) {
  var stored =
      initial ??
      {
        'id': '1',
        'name': 'Jane Doe',
        'email': 'jane@nutrix.com',
        'gender': null,
        'age': null,
        'height': null,
        'weight': null,
        'activityLevel': null,
        'goal': null,
        'targetWeight': null,
        'isSetupComplete': false,
      };

  return UserService(
    baseUrl: 'http://localhost:5000',
    client: MockClient((request) async {
      if (delay > Duration.zero) await Future<void>.delayed(delay);

      if (request.method == 'PUT' && request.url.path == '/api/users/setup') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        stored = {...stored, ...body, 'isSetupComplete': true};
        return http.Response(jsonEncode({'user': stored}), 200);
      }

      if (request.method == 'PUT' && request.url.path == '/api/users/email') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        stored = {...stored, 'email': body['newEmail']};
        return http.Response(jsonEncode({'user': stored}), 200);
      }

      if (request.method == 'PUT' && request.url.path == '/api/users/password') {
        return http.Response(jsonEncode({'message': 'Password changed successfully'}), 200);
      }

      return http.Response(jsonEncode({'user': stored}), 200);
    }),
  );
}

/// A [UserService] whose every call fails with [statusCode]/[message] —
/// for error-path tests.
UserService failingUserService({int statusCode = 500, String message = 'Server error'}) {
  return UserService(
    baseUrl: 'http://localhost:5000',
    client: MockClient((request) async {
      return http.Response(jsonEncode({'message': message}), statusCode);
    }),
  );
}
