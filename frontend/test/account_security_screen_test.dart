import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/account_security_screen.dart';
import 'package:nutrix/widgets/initials_avatar.dart';

void main() {
  Widget wrapPushed() => MultiProvider(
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
                  builder: (_) => const AccountSecurityScreen(),
                  settings: const RouteSettings(name: '/profile'),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> pumpAndOpen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(wrapPushed());
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows account/security/data sections with current email', (tester) async {
    await pumpAndOpen(tester);

    expect(find.text('Change Email'), findsOneWidget);
    expect(find.text('scheeza.wellness@email.com'), findsOneWidget);
    expect(find.text('Change Password'), findsOneWidget);
    // Two-Factor Authentication / Face ID-Biometrics removed 2026-08-22 — out of scope, no backend.
    expect(find.text('Two-Factor Authentication'), findsNothing);
    expect(find.text('Face ID / Biometrics'), findsNothing);
    expect(find.text('Export Report'), findsOneWidget);
    expect(find.text('Delete Account'), findsOneWidget);
  });

  testWidgets('tapping Change Email navigates to that screen', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('Change Email'));
    await tester.pumpAndSettle();

    expect(find.text('CURRENT EMAIL'), findsOneWidget);
  });

  testWidgets('Export Report opens the export screen', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('Export Report'));
    await tester.pumpAndSettle();
    expect(find.text('PERIOD'), findsOneWidget);
    expect(find.text('Download PDF'), findsOneWidget);
  });

  testWidgets('tapping Change Password navigates to that screen', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('Change Password'));
    await tester.pumpAndSettle();

    expect(find.text('Update Password'), findsOneWidget);
  });

  testWidgets('top-bar avatar pops back to Profile (no settings gear icon)', (tester) async {
    await pumpAndOpen(tester);

    expect(find.byIcon(Icons.settings_outlined), findsNothing);

    await tester.tap(find.byType(InitialsAvatar).first);
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('Delete Account requires confirmation before the Phase 4 notice', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('Delete Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pump();

    expect(find.textContaining('Backend integration comes in Phase 4'), findsOneWidget);
  });
}
