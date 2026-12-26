import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/config/app_info.dart';
import 'package:nutrix/screens/legal_document_screen.dart';

void main() {
  test('both documents are dated and point to the real support email and team', () {
    expect(termsAndConditionsText, startsWith('Effective date: 23 December 2026 · Last updated: 25 December 2026'));
    expect(privacyPolicyText, startsWith('Effective date: 23 December 2026 · Last updated: 26 December 2026'));
    for (final text in [termsAndConditionsText, privacyPolicyText]) {
      expect(text, contains(supportEmail));
      for (final member in fypTeam) {
        expect(text, contains(member));
      }
      expect(text, isNot(contains('placeholder')));
    }
  });

  test('the privacy policy states what the app really does with data', () {
    expect(privacyPolicyText, contains('Meal photos are never stored'));
    expect(privacyPolicyText, contains('**Microsoft Azure** runs the NutriX servers'));
    expect(privacyPolicyText, contains('bcrypt'));
    expect(privacyPolicyText, contains('Google Gemini'));
    expect(privacyPolicyText, isNot(contains('barcode'))); // Barcode Scan was removed from the app
    expect(privacyPolicyText, contains('Delete Account'));
  });

  testWidgets('the reader shows the title and scrolls the whole text', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: LegalDocumentScreen(title: 'Privacy Policy', body: privacyPolicyText)),
    );

    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.byKey(const Key('legal-summary')), findsOneWidget); // the "At a glance" box
    expect(find.text('1. Information We Collect'), findsOneWidget); // a section heading
    expect(find.text('Account information'), findsOneWidget); // a small heading
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -5000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('the marks turn into headings, bullets, numbered items and the summary', () {
    final blocks = parseLegalBlocks('## 3. Your Account\n1. Keep it safe.\n- a bullet\n> **Summary.** short\n**Small heading**\nplain line one\nline two');
    expect(blocks.map((b) => b.kind), [
      LegalBlockKind.heading,
      LegalBlockKind.numbered,
      LegalBlockKind.bullet,
      LegalBlockKind.summary,
      LegalBlockKind.subheading,
      LegalBlockKind.paragraph,
    ]);
    expect(blocks[1].number, 1);
    expect(blocks.last.text, 'plain line one line two'); // plain lines join
  });

  test('both documents have their sections in order', () {
    for (final entry in {termsAndConditionsText: 20, privacyPolicyText: 14}.entries) {
      final headings = parseLegalBlocks(entry.key).where((b) => b.kind == LegalBlockKind.heading).toList();
      expect(headings.length, entry.value);
      for (var i = 0; i < headings.length; i++) {
        expect(headings[i].text, startsWith('${i + 1}. '));
      }
    }
  });
}
