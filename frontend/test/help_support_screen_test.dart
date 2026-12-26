import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/config/app_info.dart';
import 'package:nutrix/screens/help_support_screen.dart';
import 'package:nutrix/screens/support_message_screen.dart';
import 'package:nutrix/services/support_service.dart';

import 'support/fake_token_storage.dart';

void main() {
  late List<Map<String, dynamic>> sent;

  SupportService fakeSupport({int status = 200, String? message}) {
    sent = [];
    return SupportService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        sent.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(
          jsonEncode({'message': message ?? 'Thanks! We got your message and will reply to jane@nutrix.com.'}),
          status,
        );
      }),
    );
  }

  Future<void> pumpHelp(WidgetTester tester, {SupportService? service}) async {
    tester.view.physicalSize = const Size(420, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => HelpSupportScreen(
                      supportService: service ?? fakeSupport(),
                      tokenStorage: FakeTokenStorage()..savedToken = 't',
                    ),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> typeMessage(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const Key('support-message')), text);
    await tester.pump();
  }

  testWidgets('shows contact options, every FAQ question, the version and the FYP group', (tester) async {
    await pumpHelp(tester);

    expect(find.text('Help & Support'), findsOneWidget);
    expect(find.text('Report a problem'), findsOneWidget);
    expect(find.text('Contact us'), findsOneWidget);
    expect(find.text(supportEmail), findsOneWidget);
    for (final (question, _) in helpFaq) {
      expect(find.text(question), findsOneWidget);
    }
    expect(find.text('Version $appVersionName'), findsOneWidget);
    expect(find.text(fypGroup), findsOneWidget);
    expect(find.text('Abdullah Saeed\nScheeza Ahmad\nAlyan Rasheed'), findsOneWidget);
    expect(find.text('Ihtasham ul Haq'), findsOneWidget);
  });

  testWidgets('a FAQ answer opens when its question is tapped', (tester) async {
    await pumpHelp(tester);
    final (question, answer) = helpFaq[5];

    expect(find.text(answer), findsNothing);
    await tester.tap(find.text(question));
    await tester.pumpAndSettle();
    expect(find.text(answer), findsOneWidget);
  });

  testWidgets('tapping the email copies it', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await pumpHelp(tester);

    await tester.tap(find.byKey(const Key('support-email-row')));
    await tester.pumpAndSettle();

    expect(copied, supportEmail);
    expect(find.text('Email address copied.'), findsOneWidget);
  });

  testWidgets('Report a problem: sends the message, thanks the user and goes back', (tester) async {
    await pumpHelp(tester);
    await tester.tap(find.byKey(const Key('report-problem-row')));
    await tester.pumpAndSettle();

    expect(find.text('Report a Problem'), findsOneWidget);
    final send = find.byKey(const Key('support-send'));
    expect(tester.widget<ElevatedButton>(send).onPressed, isNull); // nothing typed yet

    await typeMessage(tester, '  The scan button does nothing.  ');
    await tester.tap(send);
    await tester.pumpAndSettle();

    expect(sent.single['category'], 'problem');
    expect(sent.single['message'], 'The scan button does nothing.');
    expect(find.text('Thanks! We got your message and will reply to jane@nutrix.com.'), findsOneWidget);
    expect(find.byType(SupportMessageScreen), findsNothing);
    expect(find.byType(HelpSupportScreen), findsOneWidget);
  });

  testWidgets('Contact us starts as a question, and the type can be changed', (tester) async {
    await pumpHelp(tester);
    await tester.tap(find.byKey(const Key('contact-us-row')));
    await tester.pumpAndSettle();

    expect(find.text('Contact Us'), findsOneWidget);
    await tester.tap(find.byKey(const Key('support-category-feedback')));
    await typeMessage(tester, 'Love the Roman Urdu search!');
    await tester.tap(find.byKey(const Key('support-send')));
    await tester.pumpAndSettle();

    expect(sent.single['category'], 'feedback');
  });

  testWidgets('a message that is too short is not sent', (tester) async {
    await pumpHelp(tester);
    await tester.tap(find.byKey(const Key('report-problem-row')));
    await tester.pumpAndSettle();

    await typeMessage(tester, 'broken');
    await tester.tap(find.byKey(const Key('support-send')));
    await tester.pumpAndSettle();

    expect(find.text('Please write at least $supportMessageMinLength characters.'), findsOneWidget);
    expect(sent, isEmpty);
  });

  testWidgets('a server error keeps the message on screen so it can be sent again', (tester) async {
    await pumpHelp(
      tester,
      service: fakeSupport(status: 502, message: 'Could not send your message right now. Please try again.'),
    );
    await tester.tap(find.byKey(const Key('report-problem-row')));
    await tester.pumpAndSettle();

    await typeMessage(tester, 'The scan button does nothing.');
    await tester.tap(find.byKey(const Key('support-send')));
    await tester.pumpAndSettle();

    expect(find.text('Could not send your message right now. Please try again.'), findsOneWidget);
    expect(find.byType(SupportMessageScreen), findsOneWidget);
    expect(find.text('The scan button does nothing.'), findsOneWidget);
  });

  testWidgets('Credits opens the data sources and the animation licence', (tester) async {
    await pumpHelp(tester);
    await tester.tap(find.byKey(const Key('credits-row')));
    await tester.pumpAndSettle();
    expect(find.text('Data sources'), findsOneWidget);
    expect(find.textContaining('Data from Open Food Facts', findRichText: true), findsOneWidget);
    expect(find.textContaining('Open Government Licence v3.0', findRichText: true), findsOneWidget);
    expect(find.textContaining('FoodData Central', findRichText: true), findsWidgets);

    await tester.scrollUntilVisible(find.textContaining('MakeHuman'), 300);
    expect(find.text('Exercise animations'), findsOneWidget);
    expect(find.textContaining('CC BY 4.0'), findsWidgets);
    expect(find.textContaining('MakeHuman'), findsOneWidget);
  });

  testWidgets('Open-source licenses opens the licence list for NutriX', (tester) async {
    await pumpHelp(tester);
    await tester.scrollUntilVisible(find.byKey(const Key('licenses-row')), 200);
    await tester.tap(find.byKey(const Key('licenses-row')));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text('NutriX'), findsWidgets);
    expect(find.textContaining('NutriX team'), findsOneWidget);
  });
}
