import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/services/user_service.dart';
import 'package:nutrix/utils/birthday.dart';

/// A [UserService] backed by an in-memory "backend" — PUT /api/users/setup
/// persists into it, GET /api/users/me reflects whatever was last stored.
/// Mirrors real backend behavior (echo-then-read) so Setup->Home flows
/// stay consistent in tests without hardcoding response content that has
/// to be kept in sync with what each test happens to type in.
/// The in-memory profile photo for [fakeUserService]. [bytes] null = no photo
/// (GET answers 404). An upload stores the whole multipart body as [bytes],
/// so tests check it `contains` what they sent.
class FakePhotoStore {
  FakePhotoStore({this.bytes});
  Uint8List? bytes;
  int uploads = 0;
  int deletes = 0;
  int fetches = 0;
  String? lastUploadContentType;
}

UserService fakeUserService({
  Map<String, dynamic>? initial,
  Duration delay = Duration.zero,
  FakePhotoStore? photos,
}) {
  final photoStore = photos ?? FakePhotoStore();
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

      if (request.url.path == '/api/users/me/photo') {
        switch (request.method) {
          case 'GET':
            photoStore.fetches += 1;
            final bytes = photoStore.bytes;
            if (bytes == null) return http.Response(jsonEncode({'message': 'No profile photo'}), 404);
            return http.Response.bytes(bytes, 200, headers: {'content-type': 'image/jpeg'});
          case 'PUT':
            photoStore.uploads += 1;
            photoStore.lastUploadContentType = request.headers['content-type'];
            photoStore.bytes = request.bodyBytes;
            return http.Response(jsonEncode({'message': 'Profile photo saved'}), 200);
          case 'DELETE':
            photoStore.deletes += 1;
            photoStore.bytes = null;
            return http.Response(jsonEncode({'message': 'Profile photo removed'}), 200);
        }
      }

      if (request.method == 'PUT' && request.url.path == '/api/users/setup') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        stored = {...stored, ...body, ..._ageFromDob(body)};
        // Like the backend: complete only once every setup field is there.
        stored['isSetupComplete'] = [
          'gender', 'age', 'height', 'weight', 'activityLevel', 'goal', 'targetWeight',
        ].every((k) => stored[k] != null);
        return http.Response(jsonEncode({'user': stored}), 200);
      }

      if (request.method == 'PUT' && request.url.path == '/api/users/birthday') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        stored = {...stored, 'dateOfBirth': body['dateOfBirth'], ..._ageFromDob(body)};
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

/// Like the real backend: a saved date of birth decides the age.
Map<String, dynamic> _ageFromDob(Map<String, dynamic> body) {
  final dob = parseDateOnly(body['dateOfBirth']);
  return dob == null ? const {} : {'age': ageOn(dob, DateTime.now())};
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
