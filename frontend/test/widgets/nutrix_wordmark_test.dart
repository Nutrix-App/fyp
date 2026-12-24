import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nutrix/theme/app_colors.dart';
import 'package:nutrix/theme/app_theme.dart';
import 'package:nutrix/widgets/auth_backdrop.dart';
import 'package:nutrix/widgets/brand_motion.dart';

/// The "NutriX" text inside [root]: its style and its two spans.
({TextStyle style, Color? nutri, Color? x}) wordOf(WidgetTester tester, Finder root) {
  final text = tester.widget<Text>(find.descendant(of: root, matching: find.text('NutriX')));
  final span = text.textSpan! as TextSpan;
  final x = span.children!.single as TextSpan;
  return (style: text.style!, nutri: span.style?.color, x: x.style?.color);
}

void main() {
  Future<void> pump(WidgetTester tester, Widget child, {ThemeData? theme}) => tester.pumpWidget(
    MaterialApp(theme: theme ?? AppTheme.light, home: Scaffold(body: Center(child: child))),
  );

  testWidgets('header logo: leaf, green "Nutri", saffron "X", Roboto 900', (tester) async {
    await pump(tester, const NutrixWordmark());
    expect(find.byType(LeafMark), findsOneWidget);
    final w = wordOf(tester, find.byType(NutrixWordmark));
    expect(w.style.fontWeight, FontWeight.w900);
    expect(w.style.fontSize, 24);
    expect(w.nutri, AppColors.primary);
    expect(w.x, kSaffron);
  });

  testWidgets('Login / Signup logo has the same look, only bigger', (tester) async {
    await pump(tester, const AuthLogo());
    final w = wordOf(tester, find.byType(AuthLogo));
    expect(w.style.fontWeight, FontWeight.w900);
    expect(w.style.fontSize, 30);
    expect(w.nutri, AppColors.primary);
    expect(w.x, kSaffron);
  });

  testWidgets('dark mode uses the brighter green', (tester) async {
    await pump(tester, const NutrixWordmark(), theme: AppTheme.dark);
    expect(wordOf(tester, find.byType(NutrixWordmark)).nutri, AppColors.primaryOnDark);
  });
}
