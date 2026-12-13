import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/services/auth_service.dart';
import 'package:nutrix/services/report_service.dart';

void main() {
  ReportService serviceWith(MockClient client) => ReportService(client: client, baseUrl: 'http://localhost:5000');
  final pdf = Uint8List.fromList('%PDF-1.3 fake'.codeUnits);

  test('download GETs the period and returns the PDF with its file name', () async {
    late http.Request sent;
    final client = MockClient((request) async {
      sent = request;
      return http.Response.bytes(pdf, 200, headers: {
        'content-type': 'application/pdf',
        'content-disposition': 'attachment; filename="NutriX_Report_Last_30_days_2026-12-14.pdf"',
      });
    });

    final file = await serviceWith(client).downloadReport(token: 'jwt', period: ReportPeriod.month);

    expect(sent.method, 'GET');
    expect(sent.url.toString(), 'http://localhost:5000/api/reports/export?period=month');
    expect(sent.headers['Authorization'], 'Bearer jwt');
    expect(file.bytes, pdf);
    expect(file.fileName, 'NutriX_Report_Last_30_days_2026-12-14.pdf');
  });

  test('not enough history (422) comes back as the server message with its status', () async {
    final client = MockClient(
      (_) async => http.Response(jsonEncode({'message': 'A monthly report needs at least 30 days'}), 422),
    );

    expect(
      () => serviceWith(client).downloadReport(token: 't', period: ReportPeriod.month),
      throwsA(
        isA<AuthException>()
            .having((e) => e.message, 'message', 'A monthly report needs at least 30 days')
            .having((e) => e.statusCode, 'statusCode', 422),
      ),
    );
  });

  test('a 200 that is not a PDF is an error', () async {
    final client = MockClient((_) async => http.Response('<html></html>', 200, headers: {'content-type': 'text/html'}));
    expect(
      () => serviceWith(client).downloadReport(token: 't', period: ReportPeriod.week),
      throwsA(isA<AuthException>()),
    );
  });

  test('email POSTs the period and returns the address', () async {
    late http.Request sent;
    final client = MockClient((request) async {
      sent = request;
      return http.Response(jsonEncode({'message': 'Report sent to a@b.com', 'email': 'a@b.com'}), 200);
    });

    final email = await serviceWith(client).emailReport(token: 'jwt', period: ReportPeriod.year);

    expect(sent.method, 'POST');
    expect(sent.url.toString(), 'http://localhost:5000/api/reports/email');
    expect(jsonDecode(sent.body), {'period': 'year'});
    expect(email, 'a@b.com');
  });

  test('a network failure is a readable error', () async {
    final client = MockClient((_) async => throw http.ClientException('down'));
    expect(
      () => serviceWith(client).emailReport(token: 't', period: ReportPeriod.week),
      throwsA(isA<AuthException>().having((e) => e.message, 'message', contains('Could not connect'))),
    );
  });
}
