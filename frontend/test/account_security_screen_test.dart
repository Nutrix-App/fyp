import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/account_security_screen.dart';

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
    expect(find.text('Two-Factor Authentication'), findsOneWidget);
    expect(find.text('Face ID / Biometrics'), findsOneWidget); // typo fixed from Figma's "Âiometrics"
    expect(find.text('Export Personal Data'), findsOneWidget);
    expect(find.text('Delete Account'), findsOneWidget);

    final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
    expect(switches[0].value, isTrue); // Two-Factor default on
    expect(switches[1].value, isTrue); // Biometrics default on
  });

  testWidgets('tapping Change Email navigates to that screen', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('Change Email'));
    await tester.pumpAndSettle();

    expect(find.text('CURRENT EMAIL'), findsOneWidget);
  });

  testWidgets('toggling Two-Factor Authentication updates state', (tester) async {
    await pumpAndOpen(tester);

    final twoFactorSwitch = find.byType(Switch).first;
    expect(tester.widget<Switch>(twoFactorSwitch).value, isTrue);

    await tester.tap(twoFactorSwitch);
    await tester.pump();

    expect(tester.widget<Switch>(find.byType(Switch).first).value, isFalse);
  });

  testWidgets('Export Data shows a coming-soon snackbar', (tester) async {
    await pumpAndOpen(tester);

    await tester.tap(find.text('Export Personal Data'));
    await tester.pump();
    expect(find.textContaining('coming soon'), findsOneWidget);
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

    await tester.tap(find.byType(CircleAvatar).first);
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
