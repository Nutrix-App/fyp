import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/config/app_info.dart';
import 'package:nutrix/screens/legal_document_screen.dart';

void main() {
  test('both documents are dated and point to the real support email and team', () {
    for (final text in [termsAndConditionsText, privacyPolicyText]) {
      expect(text, startsWith('Last updated: '));
      expect(text, contains(supportEmail));
      for (final member in fypTeam) {
        expect(text, contains(member));
      }
      expect(text, isNot(contains('placeholder')));
    }
  });

  test('the privacy policy states what the app really does with data', () {
    expect(privacyPolicyText, contains('MEAL PHOTOS ARE NOT STORED'));
    expect(privacyPolicyText, contains('bcrypt'));
    expect(privacyPolicyText, contains('Google Gemini'));
    expect(privacyPolicyText, contains('Open Food Facts'));
    expect(privacyPolicyText, contains('Delete Account'));
  });

  testWidgets('the reader shows the title and scrolls the whole text', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: LegalDocumentScreen(title: 'Privacy Policy', body: privacyPolicyText)),
    );

    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.text(privacyPolicyText), findsOneWidget);
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -5000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
