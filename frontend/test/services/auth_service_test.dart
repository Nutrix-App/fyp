import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/services/auth_service.dart';

void main() {
  AuthService serviceWith(MockClient client) =>
      AuthService(client: client, baseUrl: 'http://localhost:5000');

  group('signup', () {
    test('returns an AuthResponse on 201', () async {
      final client = MockClient((request) async {
        expect(request.url.toString(), 'http://localhost:5000/api/auth/signup');
        expect(request.method, 'POST');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['name'], 'Jane Doe');
        expect(body['email'], 'jane@nutrix.com');
        expect(body['password'], 'password123');

        return http.Response(
          jsonEncode({
            'token': 'abc.def.ghi',
            'user': {
              'id': '507f1f77bcf86cd799439011',
              'name': 'Jane Doe',
              'email': 'jane@nutrix.com',
              'isSetupComplete': false,
            },
          }),
          201,
        );
      });

      final response = await serviceWith(client).signup(
        name: 'Jane Doe',
        email: 'jane@nutrix.com',
        password: 'password123',
      );

      expect(response.token, 'abc.def.ghi');
      expect(response.userId, '507f1f77bcf86cd799439011');
      expect(response.name, 'Jane Doe');
      expect(response.email, 'jane@nutrix.com');
      expect(response.isSetupComplete, isFalse);
    });

    test('throws the backend message on 409 (duplicate email)', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({'message': 'An account with this email already exists'}),
          409,
        );
      });

      expect(
        () => serviceWith(
          client,
        ).signup(name: 'Jane', email: 'jane@nutrix.com', password: 'password123'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            'An account with this email already exists',
          ),
        ),
      );
    });

    test('surfaces the first field error on a 400 validation failure', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'message': 'Validation failed',
            'errors': [
              {'msg': 'Password must be at least 8 characters', 'path': 'password'},
            ],
          }),
          400,
        );
      });

      expect(
        () => serviceWith(client).signup(name: 'Jane', email: 'jane@nutrix.com', password: 'short'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            'Password must be at least 8 characters',
          ),
        ),
      );
    });
  });

  group('login', () {
    test('returns an AuthResponse on 200', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/auth/login');
        return http.Response(
          jsonEncode({
            'token': 'jwt-token',
            'user': {
              'id': '1',
              'name': 'Jane',
              'email': 'jane@nutrix.com',
              'isSetupComplete': true,
            },
          }),
          200,
        );
      });

      final response = await serviceWith(
        client,
      ).login(email: 'jane@nutrix.com', password: 'password123');

      expect(response.token, 'jwt-token');
      expect(response.isSetupComplete, isTrue);
    });

    test('throws a generic "Invalid email or password" on 401', () async {
      final client = MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Invalid email or password'}), 401);
      });

      expect(
        () => serviceWith(client).login(email: 'jane@nutrix.com', password: 'wrong'),
        throwsA(
          isA<AuthException>().having((e) => e.message, 'message', 'Invalid email or password'),
        ),
      );
    });

    test('throws a network-failure message when the client throws', () async {
      final client = MockClient((request) async {
        throw http.ClientException('Connection refused');
      });

      expect(
        () => serviceWith(client).login(email: 'jane@nutrix.com', password: 'password123'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('Could not connect to the server'),
          ),
        ),
      );
    });

    test('throws on malformed JSON responses', () async {
      final client = MockClient((request) async {
        return http.Response('not json', 200);
      });

      expect(
        () => serviceWith(client).login(email: 'jane@nutrix.com', password: 'password123'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('Unexpected server response'),
          ),
        ),
      );
    });
  });

  group('forgotPassword', () {
    test('returns the backend message on 200', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/auth/forgot-password');
        return http.Response(
          jsonEncode({'message': 'If that email is registered, an OTP has been sent'}),
          200,
        );
      });

      final message = await serviceWith(client).forgotPassword(email: 'jane@nutrix.com');
      expect(message, 'If that email is registered, an OTP has been sent');
    });
  });

  group('resetPassword', () {
    test('returns the success message on 200', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/auth/reset-password');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['otp'], '123456');
        return http.Response(jsonEncode({'message': 'Password reset successful'}), 200);
      });

      final message = await serviceWith(
        client,
      ).resetPassword(email: 'jane@nutrix.com', otp: '123456', newPassword: 'newpassword123');
      expect(message, 'Password reset successful');
    });

    test('throws "Invalid or expired OTP" on 400', () async {
      final client = MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Invalid or expired OTP'}), 400);
      });

      expect(
        () => serviceWith(
          client,
        ).resetPassword(email: 'jane@nutrix.com', otp: '000000', newPassword: 'newpassword123'),
        throwsA(isA<AuthException>().having((e) => e.message, 'message', 'Invalid or expired OTP')),
      );
    });
  });

  group('googleSignIn', () {
    test('returns an AuthResponse on 200 and posts the idToken', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/auth/google-signin');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['idToken'], 'google-id-token');
        return http.Response(
          jsonEncode({
            'token': 'jwt-token',
            'user': {
              'id': '1',
              'name': 'Jane',
              'email': 'jane@nutrix.com',
              'isSetupComplete': false,
            },
          }),
          200,
        );
      });

      final response = await serviceWith(client).googleSignIn(idToken: 'google-id-token');
      expect(response.token, 'jwt-token');
      expect(response.isSetupComplete, isFalse);
    });

    test('throws the backend message on 409 (email already registered with a password)', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'message': 'An account with this email already exists. Please log in with your password instead.',
          }),
          409,
        );
      });

      expect(
        () => serviceWith(client).googleSignIn(idToken: 'google-id-token'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('already exists'),
          ),
        ),
      );
    });

    test('throws "Invalid Google sign-in token" on 401', () async {
      final client = MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Invalid Google sign-in token'}), 401);
      });

      expect(
        () => serviceWith(client).googleSignIn(idToken: 'bad-token'),
        throwsA(
          isA<AuthException>().having((e) => e.message, 'message', 'Invalid Google sign-in token'),
        ),
      );
    });
  });

  group('AuthException.statusCode', () {
    test('is set to the response status when the server responds with an error', () async {
      final client = MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Invalid email or password'}), 401);
      });

      expect(
        () => serviceWith(client).login(email: 'jane@nutrix.com', password: 'wrong'),
        throwsA(isA<AuthException>().having((e) => e.statusCode, 'statusCode', 401)),
      );
    });

    test('is null for a network failure (no response to take a status from)', () async {
      final client = MockClient((request) async {
        throw http.ClientException('Connection refused');
      });

      expect(
        () => serviceWith(client).login(email: 'jane@nutrix.com', password: 'password123'),
        throwsA(isA<AuthException>().having((e) => e.statusCode, 'statusCode', isNull)),
      );
    });
  });
}
