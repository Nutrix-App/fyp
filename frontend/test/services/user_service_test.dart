import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/services/auth_service.dart';
import 'package:nutrix/services/user_service.dart';
import 'package:nutrix/utils/units.dart';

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

  group('profile photo', () {
    final png = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 1, 2, 3, 4]);
    final jpeg = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 5, 6, 7, 8]);

    test('upload is a multipart PUT with the photo field and its real type', () async {
      late http.Request sent;
      final client = MockClient((request) async {
        sent = request;
        return http.Response(jsonEncode({'message': 'Profile photo saved'}), 200);
      });

      await serviceWith(client).uploadProfilePhoto(token: 'jwt-token', bytes: png);

      expect(sent.method, 'PUT');
      expect(sent.url.toString(), 'http://localhost:5000/api/users/me/photo');
      expect(sent.headers['Authorization'], 'Bearer jwt-token');
      expect(sent.headers['content-type'], startsWith('multipart/form-data'));
      final body = latin1.decode(sent.bodyBytes);
      expect(body, contains('name="photo"; filename="profile.png"'));
      expect(body, contains('content-type: image/png'));
      expect(body, contains(latin1.decode(png)));
    });

    test('upload error carries the server message', () async {
      final client = MockClient(
        (_) async => http.Response(jsonEncode({'message': 'Photo must be 2MB or smaller'}), 400),
      );
      expect(
        () => serviceWith(client).uploadProfilePhoto(token: 't', bytes: jpeg),
        throwsA(isA<AuthException>()
            .having((e) => e.message, 'message', 'Photo must be 2MB or smaller')
            .having((e) => e.statusCode, 'statusCode', 400)),
      );
    });

    test('fetch returns the image bytes, or null when there is none', () async {
      final withPhoto = MockClient(
        (_) async => http.Response.bytes(jpeg, 200, headers: {'content-type': 'image/jpeg'}),
      );
      expect(await serviceWith(withPhoto).getProfilePhoto(token: 't'), jpeg);

      final none = MockClient((_) async => http.Response('', 204));
      expect(await serviceWith(none).getProfilePhoto(token: 't'), isNull);

      // An older backend answered 404 for "no photo"; still means none.
      final oldNone = MockClient((_) async => http.Response(jsonEncode({'message': 'No profile photo'}), 404));
      expect(await serviceWith(oldNone).getProfilePhoto(token: 't'), isNull);
    });

    test('a non-image 200 is treated as an error, not a photo', () async {
      final client = MockClient((_) async => http.Response(jsonEncode({'user': {}}), 200));
      expect(() => serviceWith(client).getProfilePhoto(token: 't'), throwsA(isA<AuthException>()));
    });

    test('delete is a DELETE on the photo', () async {
      late http.Request sent;
      final client = MockClient((request) async {
        sent = request;
        return http.Response(jsonEncode({'message': 'Profile photo removed'}), 200);
      });
      await serviceWith(client).deleteProfilePhoto(token: 't');
      expect(sent.method, 'DELETE');
      expect(sent.url.path, '/api/users/me/photo');
    });

    test('imageMediaType reads the file bytes', () {
      expect(imageMediaType(png).mimeType, 'image/png');
      expect(imageMediaType(jpeg).mimeType, 'image/jpeg');
      expect(imageMediaType(Uint8List.fromList('GIF89a....'.codeUnits)).mimeType, 'image/gif');
      expect(imageMediaType(Uint8List.fromList('RIFF0000WEBPVP8 '.codeUnits)).mimeType, 'image/webp');
    });
  });

  group('date of birth', () {
    Map<String, dynamic> user({String? dob, int? age}) => {
      'id': '1',
      'name': 'Jane',
      'email': 'jane@nutrix.com',
      'age': age,
      'dateOfBirth': dob,
      'isSetupComplete': true,
    };

    test('getMe parses dateOfBirth as a date, null when missing or malformed', () async {
      Future<DateTime?> parse(String? dob) async => (await serviceWith(
        MockClient((_) async => http.Response(jsonEncode({'user': user(dob: dob)}), 200)),
      ).getMe(token: 't')).dateOfBirth;

      expect(await parse('2000-12-14'), DateTime(2000, 12, 14));
      expect(await parse(null), isNull);
      expect(await parse('14/12/2000'), isNull);
    });

    test('updateSetup sends dateOfBirth as YYYY-MM-DD', () async {
      late http.Request sent;
      final client = MockClient((request) async {
        sent = request;
        return http.Response(jsonEncode({'user': user(dob: '2001-03-05', age: 25)}), 200);
      });

      await serviceWith(client).updateSetup(token: 't', gender: 'female', dateOfBirth: DateTime(2001, 3, 5));

      final body = jsonDecode(sent.body) as Map<String, dynamic>;
      expect(body['dateOfBirth'], '2001-03-05');
      expect(body.containsKey('age'), isFalse);
    });

    test('updateBirthday PUTs /api/users/birthday and returns the profile', () async {
      late http.Request sent;
      final client = MockClient((request) async {
        sent = request;
        return http.Response(jsonEncode({'user': user(dob: '1999-07-01', age: 27)}), 200);
      });

      final saved = await serviceWith(client).updateBirthday(token: 'jwt', dateOfBirth: DateTime(1999, 7, 1));

      expect(sent.method, 'PUT');
      expect(sent.url.toString(), 'http://localhost:5000/api/users/birthday');
      expect(sent.headers['Authorization'], 'Bearer jwt');
      expect(jsonDecode(sent.body), {'dateOfBirth': '1999-07-01'});
      expect(saved.dateOfBirth, DateTime(1999, 7, 1));
      expect(saved.age, 27);
    });

    test('updateBirthday surfaces the validation message on 400', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'message': 'Validation failed',
            'errors': [
              {'msg': 'Date of birth cannot be in the future'},
            ],
          }),
          400,
        ),
      );

      expect(
        () => serviceWith(client).updateBirthday(token: 't', dateOfBirth: DateTime(2100, 1, 1)),
        throwsA(isA<AuthException>().having((e) => e.message, 'message', 'Date of birth cannot be in the future')),
      );
    });
  });

  group('units and stats', () {
    Map<String, dynamic> user({String? heightUnit, String? weightUnit, Object? custom}) => {
      'id': '1',
      'name': 'Jane',
      'email': 'jane@nutrix.com',
      'height': 175,
      'weight': 72,
      'targetWeight': 70,
      'heightUnit': heightUnit,
      'weightUnit': weightUnit,
      'customCalorieGoal': custom,
      'isSetupComplete': true,
    };

    test('getMe parses units and the custom goal; old accounts default to cm/kg and AUTO', () async {
      Future<UserProfileData> parse(Map<String, dynamic> u) => serviceWith(
        MockClient((_) async => http.Response(jsonEncode({'user': u}), 200)),
      ).getMe(token: 't');

      final picked = await parse(user(heightUnit: 'ftin', weightUnit: 'lb', custom: 1800));
      expect(picked.heightUnit, HeightUnit.ftIn);
      expect(picked.weightUnit, WeightUnit.lb);
      expect(picked.customCalorieGoal, 1800);

      final old = await parse(user());
      expect(old.heightUnit, HeightUnit.cm);
      expect(old.weightUnit, WeightUnit.kg);
      expect(old.customCalorieGoal, isNull);
    });

    test('updateStats always sends customCalorieGoal, null meaning AUTO', () async {
      final bodies = <Map<String, dynamic>>[];
      final client = MockClient((request) async {
        expect(request.method, 'PUT');
        expect(request.url.path, '/api/users/setup');
        expect(request.headers['Authorization'], 'Bearer jwt');
        bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(jsonEncode({'user': user(custom: bodies.last['customCalorieGoal'])}), 200);
      });

      final saved = await serviceWith(client).updateStats(
        token: 'jwt',
        height: 180,
        weight: 75,
        targetWeight: 70,
        heightUnit: HeightUnit.ftIn,
        weightUnit: WeightUnit.lb,
        customCalorieGoal: 1800,
      );
      await serviceWith(client).updateStats(
        token: 'jwt',
        height: 180,
        weight: 75,
        targetWeight: 70,
        heightUnit: HeightUnit.cm,
        weightUnit: WeightUnit.kg,
        customCalorieGoal: null,
      );

      expect(bodies[0], {
        'height': 180.0,
        'weight': 75.0,
        'targetWeight': 70.0,
        'heightUnit': 'ftin',
        'weightUnit': 'lb',
        'customCalorieGoal': 1800,
      });
      expect(saved.customCalorieGoal, 1800);
      expect(bodies[1].containsKey('customCalorieGoal'), isTrue);
      expect(bodies[1]['customCalorieGoal'], isNull);
    });

    test('updateUnits sends only the two units', () async {
      late http.Request sent;
      final client = MockClient((request) async {
        sent = request;
        return http.Response(jsonEncode({'user': user(heightUnit: 'ftin', weightUnit: 'kg')}), 200);
      });

      final saved = await serviceWith(
        client,
      ).updateUnits(token: 't', heightUnit: HeightUnit.ftIn, weightUnit: WeightUnit.kg);

      expect(sent.url.path, '/api/users/setup');
      expect(jsonDecode(sent.body), {'heightUnit': 'ftin', 'weightUnit': 'kg'});
      expect(saved.heightUnit, HeightUnit.ftIn);
    });

    test('updateStats surfaces the validation message on 400', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'message': 'Validation failed',
            'errors': [
              {'msg': 'customCalorieGoal must be between 800 and 6000'},
            ],
          }),
          400,
        ),
      );

      expect(
        () => serviceWith(client).updateStats(
          token: 't',
          height: 175,
          weight: 72,
          targetWeight: 70,
          heightUnit: HeightUnit.cm,
          weightUnit: WeightUnit.kg,
          customCalorieGoal: 7000,
        ),
        throwsA(isA<AuthException>().having((e) => e.statusCode, 'statusCode', 400)),
      );
    });
  });
}
