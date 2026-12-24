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
import 'package:nutrix/services/report_saving/save_report.dart' show SavedReport;
import 'package:nutrix/services/report_service.dart';
import 'package:nutrix/widgets/progress_download_button.dart';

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
            saver: (file) async {
              saved.add(file);
              return SavedReport(place: 'Downloads', fileName: file.fileName);
            },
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

  testWidgets('Download fetches the chosen period, saves the PDF on the phone and says where', (tester) async {
    final saved = await pump(tester);

    await tester.tap(find.text('Last 30 days'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('download-report')));
    await tester.pumpAndSettle();

    expect(requests.single.url.queryParameters['period'], 'month');
    expect(requests.single.headers['Authorization'], 'Bearer tok');
    expect(saved.single.bytes, pdf);
    expect(saved.single.fileName, 'NutriX_Report_Last_7_days_2026-12-14.pdf');
    expect(find.text('Report saved in Downloads'), findsOneWidget);
    expect(find.byKey(const Key('report-notice')), findsNothing); // full history: no note
  });

  testWidgets('Download turns into a filling progress bar, then a tick, then back to the button', (tester) async {
    final gate = Completer<http.Response>();
    reply = (_) => gate.future;
    await pump(tester);

    await tester.tap(find.byKey(const Key('download-report')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    // While the server builds the PDF the bar creeps forward by itself.
    expect(find.text('Download PDF'), findsNothing);
    expect(find.textContaining('Preparing PDF'), findsOneWidget);
    expect(find.text('Preparing PDF… 0%'), findsNothing);
    expect(tester.widget<OutlinedButton>(find.byKey(const Key('email-report'))).onPressed, isNull);

    gate.complete(http.Response.bytes(pdf, 200, headers: {'content-type': 'application/pdf'}));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.byKey(const Key('download-tick')), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byKey(const Key('download-tick')), findsNothing);
    expect(find.text('Download PDF'), findsOneWidget);
    expect(find.text('Report saved in Downloads'), findsOneWidget);
  });

  testWidgets('a shorter meal history: the report is still saved, with the note on screen', (tester) async {
    const note = 'Your meal history starts 21 Aug 2026 (125 days), so this report covers those 125 days, not the full 12 months.';
    reply = (_) async => http.Response.bytes(pdf, 200, headers: {
      'content-type': 'application/pdf',
      'content-disposition': 'attachment; filename="NutriX_Report_Last_12_months_2026-12-23.pdf"',
      'x-report-notice': Uri.encodeComponent(note),
    });
    final saved = await pump(tester);

    await tester.tap(find.text('Last 12 months'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('download-report')));
    await tester.pumpAndSettle();

    expect(saved.single.notice, note);
    expect(find.text(note), findsOneWidget);
    expect(find.text('Report saved in Downloads'), findsOneWidget);

    // Picking another period clears the note.
    await tester.tap(find.text('Last 7 days'));
    await tester.pump();
    expect(find.text(note), findsNothing);
  });

  testWidgets('the email answer\'s note shows too', (tester) async {
    reply = (_) async => http.Response(
      jsonEncode({'email': 'x@y.com', 'notice': "You haven't logged any meals yet, so this report has no meals in it."}),
      200,
    );
    await pump(tester);
    await tester.tap(find.byKey(const Key('email-report')));
    await tester.pumpAndSettle();

    expect(find.text('Report sent to x@y.com'), findsOneWidget);
    expect(find.textContaining("haven't logged any meals"), findsOneWidget);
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
    expect(tester.widget<ProgressDownloadButton>(find.byKey(const Key('download-report'))).onPressed, isNull);
    expect(tester.widget<OutlinedButton>(find.byKey(const Key('email-report'))).onPressed, isNull);

    gate.complete(http.Response(jsonEncode({'email': 'x@y.com'}), 200));
    await tester.pumpAndSettle();
    expect(tester.widget<ProgressDownloadButton>(find.byKey(const Key('download-report'))).onPressed, isNotNull);
  });

  testWidgets('no saved token asks to log in again, without calling the server', (tester) async {
    await pump(tester, tokens: FakeTokenStorage());

    await tester.tap(find.byKey(const Key('download-report')));
    await tester.pumpAndSettle();

    expect(find.text('Please log in again.'), findsOneWidget);
    expect(requests, isEmpty);
  });

  testWidgets('if the phone cannot save the PDF, the user is told to try Email', (tester) async {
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
            saver: (_) async => throw StateError('no storage'),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('download-report')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Try Email instead'), findsOneWidget);
  });
}
