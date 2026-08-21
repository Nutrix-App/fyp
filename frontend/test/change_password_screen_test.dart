import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/change_password_screen.dart';
import 'package:nutrix/services/user_service.dart';

import 'support/fake_token_storage.dart';

void main() {
  Widget wrapPushed({UserService? userService, FakeTokenStorage? tokenStorage}) => MultiProvider(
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
                  builder: (_) => ChangePasswordScreen(
                    userService: userService,
                    tokenStorage: tokenStorage,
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

  Future<void> pumpAndOpen(
    WidgetTester tester, {
    UserService? userService,
    FakeTokenStorage? tokenStorage,
  }) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrapPushed(userService: userService, tokenStorage: tokenStorage));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the form fields', (tester) async {
    await pumpAndOpen(tester);

    expect(find.text('Current Password'), findsOneWidget);
    expect(find.text('New Password'), findsOneWidget);
    expect(find.text('Confirm New Password'), findsOneWidget);
    expect(find.text('Update Password'), findsOneWidget);
  });

  testWidgets('empty submission shows validation errors', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('Update Password'));
    await tester.pump();

    expect(find.text('Enter your current password'), findsWidgets);
    expect(find.text('Enter a new password'), findsOneWidget);
    expect(find.text('Confirm your new password'), findsOneWidget);
  });

  testWidgets('mismatched confirm-password shows an error', (tester) async {
    await pumpAndOpen(tester);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'CurrentPass1');
    await tester.enterText(fields.at(1), 'NewPassword1');
    await tester.enterText(fields.at(2), 'DifferentPassword1');
    await tester.tap(find.text('Update Password'));
    await tester.pump();

    expect(find.text('Passwords do not match'), findsOneWidget);
  });

  testWidgets('valid submission calls the backend and pops back', (tester) async {
    final tokenStorage = FakeTokenStorage()..savedToken = 'tok-123';
    http.Request? capturedRequest;
    final userService = UserService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        capturedRequest = request;
        return http.Response(jsonEncode({'message': 'Password updated successfully'}), 200);
      }),
    );

    await pumpAndOpen(tester, userService: userService, tokenStorage: tokenStorage);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'CurrentPass1');
    await tester.enterText(fields.at(1), 'NewPassword1');
    await tester.enterText(fields.at(2), 'NewPassword1');
    await tester.tap(find.text('Update Password'));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget); // popped back
    expect(capturedRequest, isNotNull);
    expect(capturedRequest!.method, 'PUT');
    expect(capturedRequest!.url.path, '/api/users/password');
    final body = jsonDecode(capturedRequest!.body) as Map<String, dynamic>;
    expect(body['currentPassword'], 'CurrentPass1');
    expect(body['newPassword'], 'NewPassword1');
  });

  testWidgets('a backend error shows an inline banner and stays on the form', (tester) async {
    final tokenStorage = FakeTokenStorage()..savedToken = 'tok-123';
    final userService = UserService(
      baseUrl: 'http://localhost:5000',
      client: MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Current password is incorrect'}), 401);
      }),
    );

    await pumpAndOpen(tester, userService: userService, tokenStorage: tokenStorage);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'WrongPass1');
    await tester.enterText(fields.at(1), 'NewPassword1');
    await tester.enterText(fields.at(2), 'NewPassword1');
    await tester.tap(find.text('Update Password'));
    await tester.pumpAndSettle();

    expect(find.text('Current password is incorrect'), findsOneWidget);
    expect(find.text('Open'), findsNothing); // did not pop
  });
}
