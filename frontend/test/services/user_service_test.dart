import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/services/auth_service.dart';
import 'package:nutrix/services/user_service.dart';

void main() {
  UserService serviceWith(MockClient client) =>
      UserService(client: client, baseUrl: 'http://localhost:5000');

  group('getMe', () {
    test('sends the Authorization header and parses a full profile', () async {
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.toString(), 'http://localhost:5000/api/users/me');
        expect(request.headers['Authorization'], 'Bearer jwt-token');

        return http.Response(
          jsonEncode({
            'user': {
              'id': '1',
              'name': 'Jane Doe',
              'email': 'jane@nutrix.com',
              'gender': 'female',
              'age': 28,
              'height': 175,
              'weight': 70,
              'activityLevel': 'light',
              'goal': 'maintain_weight',
              'targetWeight': 68,
              'isSetupComplete': true,
            },
          }),
          200,
        );
      });

      final profile = await serviceWith(client).getMe(token: 'jwt-token');

      expect(profile.id, '1');
      expect(profile.name, 'Jane Doe');
      expect(profile.email, 'jane@nutrix.com');
      expect(profile.gender, 'female');
      expect(profile.age, 28);
      expect(profile.heightCm, 175.0);
      expect(profile.weightKg, 70.0);
      expect(profile.activityLevel, 'light');
      expect(profile.goal, 'maintain_weight');
      expect(profile.targetWeightKg, 68.0);
      expect(profile.isSetupComplete, isTrue);
    });

    test('parses a pre-Setup profile with null setup fields', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'user': {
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
            },
          }),
          200,
        );
      });

      final profile = await serviceWith(client).getMe(token: 'jwt-token');

      expect(profile.gender, isNull);
      expect(profile.heightCm, isNull);
      expect(profile.isSetupComplete, isFalse);
    });

    test('throws "Not authorized" on 401 (missing/invalid token)', () async {
      final client = MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Not authorized, invalid token'}), 401);
      });

      expect(
        () => serviceWith(client).getMe(token: 'bad-token'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            'Not authorized, invalid token',
          ),
        ),
      );
    });

    test('throws a network-failure message when the client throws', () async {
      final client = MockClient((request) async {
        throw http.ClientException('Connection refused');
      });

      expect(
        () => serviceWith(client).getMe(token: 'jwt-token'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('Could not connect to the server'),
          ),
        ),
      );
    });
  });

  group('updateSetup', () {
    test('PUTs only the provided fields and parses the response', () async {
      final client = MockClient((request) async {
        expect(request.method, 'PUT');
        expect(request.url.toString(), 'http://localhost:5000/api/users/setup');
        expect(request.headers['Authorization'], 'Bearer jwt-token');

        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body, {
          'gender': 'male',
          'age': 25,
          'height': 175.0,
          'weight': 70.0,
          'activityLevel': 'light',
          'goal': 'maintain_weight',
          'targetWeight': 65.0,
        });

        return http.Response(
          jsonEncode({
            'user': {
              'id': '1',
              'name': 'Jane Doe',
              'email': 'jane@nutrix.com',
              'gender': 'male',
              'age': 25,
              'height': 175,
              'weight': 70,
              'activityLevel': 'light',
              'goal': 'maintain_weight',
              'targetWeight': 65,
              'isSetupComplete': true,
            },
          }),
          200,
        );
      });

      final profile = await serviceWith(client).updateSetup(
        token: 'jwt-token',
        gender: 'male',
        age: 25,
        height: 175.0,
        weight: 70.0,
        activityLevel: 'light',
        goal: 'maintain_weight',
        targetWeight: 65.0,
      );

      expect(profile.isSetupComplete, isTrue);
      expect(profile.goal, 'maintain_weight');
    });

    test('throws a field-specific message on a 400 validation failure', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'message': 'Validation failed',
            'errors': [
              {'msg': 'age must be between 1 and 120', 'path': 'age'},
            ],
          }),
          400,
        );
      });

      expect(
        () => serviceWith(client).updateSetup(token: 'jwt-token', age: 999),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            'age must be between 1 and 120',
          ),
        ),
      );
    });

    test('throws "Not authorized" on 401', () async {
      final client = MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Not authorized, no token'}), 401);
      });

      expect(
        () => serviceWith(client).updateSetup(token: 'jwt-token', goal: 'lose_weight'),
        throwsA(
          isA<AuthException>().having((e) => e.message, 'message', 'Not authorized, no token'),
        ),
      );
    });

    test('a 401 AuthException carries statusCode 401', () async {
      final client = MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Not authorized, no token'}), 401);
      });

      expect(
        () => serviceWith(client).updateSetup(token: 'jwt-token', goal: 'lose_weight'),
        throwsA(isA<AuthException>().having((e) => e.statusCode, 'statusCode', 401)),
      );
    });
  });

  group('deleteAccount', () {
    test('sends DELETE with the Authorization header', () async {
      final client = MockClient((request) async {
        expect(request.method, 'DELETE');
        expect(request.url.toString(), 'http://localhost:5000/api/users/me');
        expect(request.headers['Authorization'], 'Bearer jwt-token');
        return http.Response(jsonEncode({'message': 'Account deleted successfully'}), 200);
      });

      await serviceWith(client).deleteAccount(token: 'jwt-token');
      // No return value to assert on — reaching here without throwing is
      // the success signal.
    });

    test('throws "Not authorized" on 401', () async {
      final client = MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Not authorized, invalid token'}), 401);
      });

      expect(
        () => serviceWith(client).deleteAccount(token: 'bad-token'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            'Not authorized, invalid token',
          ),
        ),
      );
    });

    test('throws a network-failure message when the client throws', () async {
      final client = MockClient((request) async {
        throw http.ClientException('Connection refused');
      });

      expect(
        () => serviceWith(client).deleteAccount(token: 'jwt-token'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('Could not connect to the server'),
          ),
        ),
      );
    });
  });
}
