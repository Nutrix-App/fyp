import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/config/app_info.dart';
import 'package:nutrix/services/auth_service.dart' show AuthException;
import 'package:nutrix/services/support_service.dart';

void main() {
  late List<http.Request> sent;
  SupportService serviceReturning(int status, Object body) {
    sent = [];
    return SupportService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        sent.add(request);
        return http.Response(jsonEncode(body), status);
      }),
    );
  }

  test('POSTs the message with the app version and platform, returns the thanks', () async {
    final service = serviceReturning(200, {'message': 'Thanks! We got your message and will reply to a@b.com.'});

    final thanks = await service.send(token: 'jwt', category: SupportCategory.problem, message: 'Scan does nothing');

    expect(thanks, 'Thanks! We got your message and will reply to a@b.com.');
    expect(sent.single.method, 'POST');
    expect(sent.single.url.toString(), 'http://localhost:5000/api/support');
    expect(sent.single.headers['Authorization'], 'Bearer jwt');
    expect(jsonDecode(sent.single.body), {
      'category': 'problem',
      'message': 'Scan does nothing',
      'appVersion': appVersion,
      'platform': SupportService.platformName,
    });
  });

  test('a validation error shows the field message', () async {
    final service = serviceReturning(400, {
      'message': 'Validation failed',
      'errors': [
        {'msg': 'Your message should be 10 to 2000 characters'},
      ],
    });
    expect(
      () => service.send(token: 't', category: SupportCategory.feedback, message: 'hi'),
      throwsA(isA<AuthException>().having((e) => e.message, 'message', 'Your message should be 10 to 2000 characters')),
    );
  });

  test('the server message for 429 / 502', () async {
    final service = serviceReturning(429, {'message': 'You have sent several messages in the last hour.'});
    expect(
      () => service.send(token: 't', category: SupportCategory.question, message: 'A long enough question'),
      throwsA(
        isA<AuthException>()
            .having((e) => e.statusCode, 'statusCode', 429)
            .having((e) => e.message, 'message', 'You have sent several messages in the last hour.'),
      ),
    );
  });

  test('no connection gives a readable message', () async {
    final service = SupportService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((_) async => throw http.ClientException('offline')),
    );
    expect(
      () => service.send(token: 't', category: SupportCategory.problem, message: 'Something broke here'),
      throwsA(isA<AuthException>().having((e) => e.message, 'message', contains('Could not connect'))),
    );
  });
}
