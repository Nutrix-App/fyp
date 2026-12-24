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
    expect(file.notice, isNull);
  });

  test('download reports progress as the bytes arrive, ending at 1', () async {
    final client = MockClient.streaming((request, _) async {
      final chunks = Stream<List<int>>.fromIterable([pdf.sublist(0, 4), pdf.sublist(4)]);
      return http.StreamedResponse(chunks, 200,
          contentLength: pdf.length, headers: {'content-type': 'application/pdf'});
    });
    final seen = <double>[];
    final file = await serviceWith(client).downloadReport(token: 't', period: ReportPeriod.week, onProgress: seen.add);
    expect(file.bytes, pdf);
    expect(seen, [4 / pdf.length, 1.0]);
  });

  test('a shorter meal history: the PDF comes with the decoded X-Report-Notice', () async {
    const note = 'Your meal history starts 21 Aug 2026 (125 days), so this report covers those 125 days, not the full 12 months.';
    final client = MockClient(
      (_) async => http.Response.bytes(pdf, 200, headers: {
        'content-type': 'application/pdf',
        'x-report-notice': Uri.encodeComponent(note),
      }),
    );
    final file = await serviceWith(client).downloadReport(token: 't', period: ReportPeriod.year);
    expect(file.notice, note);
    expect(file.fileName, 'NutriX_Report_year.pdf'); // no Content-Disposition: a fallback name
  });

  test('a server error comes back as its message with its status', () async {
    final client = MockClient((_) async => http.Response(jsonEncode({'message': 'Server error'}), 500));

    expect(
      () => serviceWith(client).downloadReport(token: 't', period: ReportPeriod.month),
      throwsA(
        isA<AuthException>()
            .having((e) => e.message, 'message', 'Server error')
            .having((e) => e.statusCode, 'statusCode', 500),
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
      return http.Response(
        jsonEncode({'message': 'Report sent to a@b.com', 'email': 'a@b.com', 'notice': 'Short history note'}),
        200,
      );
    });

    final emailed = await serviceWith(client).emailReport(token: 'jwt', period: ReportPeriod.year);

    expect(sent.method, 'POST');
    expect(sent.url.toString(), 'http://localhost:5000/api/reports/email');
    expect(jsonDecode(sent.body), {'period': 'year'});
    expect(emailed.email, 'a@b.com');
    expect(emailed.notice, 'Short history note');
  });

  test('a network failure is a readable error', () async {
    final client = MockClient((_) async => throw http.ClientException('down'));
    expect(
      () => serviceWith(client).emailReport(token: 't', period: ReportPeriod.week),
      throwsA(isA<AuthException>().having((e) => e.message, 'message', contains('Could not connect'))),
    );
  });
}
