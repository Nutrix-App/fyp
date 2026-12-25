import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/profile_provider.dart';

import 'package:nutrix/screens/export_report_screen.dart';
import 'package:nutrix/screens/help_support_screen.dart';
import 'package:nutrix/screens/legal_document_screen.dart';
import 'package:nutrix/theme/app_colors.dart';
import 'package:nutrix/theme/app_theme.dart';
import 'package:nutrix/widgets/page_header.dart';

void main() {
  Future<void> pumpHeader(WidgetTester tester, Widget header, {ThemeData? theme}) async {
    tester.view.physicalSize = const Size(390, 300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      body: Padding(padding: const EdgeInsets.all(20), child: header),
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

  testWidgets('title is green and centred on the screen; the back arrow is green in a circle', (tester) async {
    await pumpHeader(tester, const PageHeader(title: 'Export Report'));

    final title = tester.widget<Text>(find.text('Export Report'));
    expect(title.style!.color, AppColors.primary);
    expect(tester.getCenter(find.text('Export Report')).dx, closeTo(195, 1));

    final arrow = tester.widget<Icon>(find.byIcon(Icons.arrow_back_rounded));
    expect(arrow.color, AppColors.primary);
    final circle = tester.widget<Material>(
      find.ancestor(of: find.byIcon(Icons.arrow_back_rounded), matching: find.byType(Material)).first,
    );
    expect(circle.shape, isA<CircleBorder>());
  });

  testWidgets('a wide trailing widget does not push the title off centre', (tester) async {
    await pumpHeader(
      tester,
      PageHeader(
        title: 'Edit Stats',
        sideSpace: 72,
        trailing: TextButton(onPressed: () {}, child: const Text('Save')),
      ),
    );
    expect(tester.getCenter(find.text('Edit Stats')).dx, closeTo(195, 1));
    expect(find.text('Save'), findsOneWidget);
  });

  testWidgets('the back button goes back', (tester) async {
    await pumpHeader(tester, const PageHeader(title: 'Reminders'));
    await tester.tap(find.byType(CircleBackButton));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Reminders'), findsNothing);
  });

  testWidgets('dark mode uses the bright green', (tester) async {
    await pumpHeader(tester, const PageHeader(title: 'Help & Support'), theme: AppTheme.dark);
    expect(tester.widget<Text>(find.text('Help & Support')).style!.color, AppColors.primaryOnDark);
    expect(tester.widget<Icon>(find.byIcon(Icons.arrow_back_rounded)).color, AppColors.primaryOnDark);
  });

  testWidgets('settings pages use the shared header', (tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final screen in <Widget>[
      const ExportReportScreen(),
      const HelpSupportScreen(),
      const LegalDocumentScreen(title: 'Terms & Conditions', body: 'Hello'),
    ]) {
      await tester.pumpWidget(
        ChangeNotifierProvider(create: (_) => ProfileProvider(), child: MaterialApp(home: screen)),
      );
      await tester.pump();
      expect(find.byType(PageHeader), findsOneWidget, reason: '${screen.runtimeType}');
      expect(find.byType(CircleBackButton), findsOneWidget);
    }
  });
}
