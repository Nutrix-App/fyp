import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/export_report_screen.dart';
import 'package:nutrix/services/report_service.dart';

import 'support/fake_token_storage.dart';

void main() {
  final pdf = Uint8List.fromList('%PDF-1.3 fake'.codeUnits);

  // Fake backend: records requests; [reply] decides each answer.
  late List<http.Request> requests;
  late Future<http.Response> Function(http.Request) reply;

  setUp(() {
    requests = [];
    reply = (request) async {
      if (request.url.path == '/api/reports/export') {
        return http.Response.bytes(pdf, 200, headers: {
          'content-type': 'application/pdf',
          'content-disposition': 'attachment; filename="NutriX_Report_Last_7_days_2026-12-14.pdf"',
        });
      }
      return http.Response(jsonEncode({'message': 'sent', 'email': 'scheeza.wellness@email.com'}), 200);
    };
  });

  Future<List<ReportFile>> pump(WidgetTester tester, {FakeTokenStorage? tokens}) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final saved = <ReportFile>[];
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ProfileProvider(),
        child: MaterialApp(
          home: ExportReportScreen(
            reportService: ReportService(
              baseUrl: 'http://localhost:5000',
              client: MockClient((r) {
                requests.add(r);
                return reply(r);
              }),
            ),
            tokenStorage: tokens ?? (FakeTokenStorage()..savedToken = 'tok'),
            saver: (file) async => saved.add(file),
          ),
        ),
      ),
    );
    return saved;
  }

  testWidgets('shows the three periods, what is inside, and both actions', (tester) async {
    await pump(tester);

    expect(find.text('Last 7 days'), findsOneWidget);
    expect(find.text('Last 30 days'), findsOneWidget);
    expect(find.text('Last 12 months'), findsOneWidget);
    expect(find.textContaining('BMI, activity level'), findsOneWidget);
    expect(find.text('Download PDF'), findsOneWidget);
    expect(find.text('Email to me'), findsOneWidget);
    expect(find.text('Sent to scheeza.wellness@email.com'), findsOneWidget);
  });

  testWidgets('Download fetches the chosen period and hands the PDF to the phone', (tester) async {
    final saved = await pump(tester);

    await tester.tap(find.text('Last 30 days'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('download-report')));
    await tester.pumpAndSettle();

    expect(requests.single.url.queryParameters['period'], 'month');
    expect(requests.single.headers['Authorization'], 'Bearer tok');
    expect(saved.single.bytes, pdf);
    expect(saved.single.fileName, 'NutriX_Report_Last_7_days_2026-12-14.pdf');
  });

  testWidgets('not enough history: the server message shows and nothing is saved', (tester) async {
    reply = (_) async => http.Response(
      jsonEncode({'message': 'Your meal history starts 10 Dec 2026 (5 days). A yearly report needs at least 365 days.'}),
      422,
    );
    final saved = await pump(tester);

    await tester.tap(find.text('Last 12 months'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('download-report')));
    await tester.pumpAndSettle();

    expect(find.textContaining('needs at least 365 days'), findsOneWidget);
    expect(saved, isEmpty);

    // Picking another period clears the message.
    await tester.tap(find.text('Last 7 days'));
    await tester.pump();
    expect(find.textContaining('needs at least 365 days'), findsNothing);
  });

  testWidgets('Email sends the chosen period and confirms the address', (tester) async {
    await pump(tester);

    await tester.tap(find.byKey(const Key('email-report')));
    await tester.pumpAndSettle();

    expect(requests.single.method, 'POST');
    expect(jsonDecode(requests.single.body), {'period': 'week'});
    expect(find.text('Report sent to scheeza.wellness@email.com'), findsOneWidget);
  });

  testWidgets('while one action runs, both buttons are disabled and it shows a spinner', (tester) async {
    final gate = Completer<http.Response>();
    reply = (_) => gate.future;
    await pump(tester);

    await tester.tap(find.byKey(const Key('email-report')));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.widget<ElevatedButton>(find.byKey(const Key('download-report'))).onPressed, isNull);
    expect(tester.widget<OutlinedButton>(find.byKey(const Key('email-report'))).onPressed, isNull);

    gate.complete(http.Response(jsonEncode({'email': 'x@y.com'}), 200));
    await tester.pumpAndSettle();
    expect(tester.widget<ElevatedButton>(find.byKey(const Key('download-report'))).onPressed, isNotNull);
  });

  testWidgets('no saved token asks to log in again, without calling the server', (tester) async {
    await pump(tester, tokens: FakeTokenStorage());

    await tester.tap(find.byKey(const Key('download-report')));
    await tester.pumpAndSettle();

    expect(find.text('Please log in again.'), findsOneWidget);
    expect(requests, isEmpty);
  });

  testWidgets('if the phone cannot open the PDF, the user is told to try Email', (tester) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ProfileProvider(),
        child: MaterialApp(
          home: ExportReportScreen(
            reportService: ReportService(baseUrl: 'http://localhost:5000', client: MockClient(reply)),
            tokenStorage: FakeTokenStorage()..savedToken = 'tok',
            saver: (_) async => throw StateError('no share sheet'),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('download-report')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Try Email instead'), findsOneWidget);
  });
}
