import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/change_email_screen.dart';

import 'support/fake_token_storage.dart';
import 'support/fake_user_service.dart';

void main() {
  Widget wrapPushed() {
    final tokenStorage = FakeTokenStorage()..savedToken = 'test-token';
    final userService = fakeUserService(
      initial: {
        'id': '1',
        'name': 'Scheeza',
        'email': 'scheeza.wellness@email.com',
        'gender': null,
        'age': null,
        'height': null,
        'weight': null,
        'activityLevel': null,
        'goal': null,
        'targetWeight': null,
        'isSetupComplete': true,
      },
    );

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => HistoryProvider()),
        ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ChangeEmailScreen(
                      tokenStorage: tokenStorage,
                      userService: userService,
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
  }

  Future<void> pumpAndOpen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrapPushed());
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the current email and form fields', (tester) async {
    await pumpAndOpen(tester);

    expect(find.text('scheeza.wellness@email.com'), findsOneWidget);
    expect(find.text('New Email Address'), findsOneWidget);
    expect(find.text('Current Password'), findsOneWidget);
    expect(find.text('Update Email'), findsOneWidget);
  });

  testWidgets('empty submission shows validation errors', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('Update Email'));
    await tester.pump();

    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Enter your current password to confirm'), findsOneWidget);
  });

  testWidgets('same-as-current email is rejected', (tester) async {
    await pumpAndOpen(tester);

    await tester.enterText(find.byType(TextFormField).first, 'scheeza.wellness@email.com');
    await tester.enterText(find.byType(TextFormField).last, 'password123');
    await tester.tap(find.text('Update Email'));
    await tester.pump();

    expect(find.text('This is already your current email'), findsOneWidget);
  });

  testWidgets('valid submission updates the email and pops back', (tester) async {
    await pumpAndOpen(tester);

    await tester.enterText(find.byType(TextFormField).first, 'new.email@example.com');
    await tester.enterText(find.byType(TextFormField).last, 'password123');
    await tester.tap(find.text('Update Email'));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget); // popped back
  });
}
