import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrix/screens/exercise_screen.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/theme/app_colors.dart';
import 'package:nutrix/theme/app_text_styles.dart';
import 'package:nutrix/theme/app_theme.dart';
import 'package:provider/provider.dart';

// The const heading/body styles carry light-mode text colors; the *Of
// helpers must switch to the dark palette so text stays readable.
void main() {
  Future<BuildContext> contextFor(WidgetTester tester, ThemeData theme) async {
    late BuildContext captured;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Builder(builder: (context) {
          captured = context;
          return const SizedBox();
        }),
      ),
    );
    return captured;
  }

  testWidgets('light theme keeps the light text colors', (tester) async {
    final context = await contextFor(tester, AppTheme.light);
    expect(AppTextStyles.headingOf(context).color, AppColors.textPrimary);
    expect(AppTextStyles.bodyOf(context).color, AppColors.textSecondary);
    expect(AppTextStyles.taglineOf(context).color, AppColors.textSecondary);
    expect(AppTextStyles.headingOf(context).fontSize, AppTextStyles.heading.fontSize);
  });

  testWidgets('dark theme switches to the dark text colors', (tester) async {
    final context = await contextFor(tester, AppTheme.dark);
    expect(AppTextStyles.headingOf(context).color, AppColors.darkTextPrimary);
    expect(AppTextStyles.bodyOf(context).color, AppColors.darkTextSecondary);
    expect(AppTextStyles.taglineOf(context).color, AppColors.darkTextSecondary);
  });

  testWidgets('an Exercise screen heading is readable in dark mode', (tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ExerciseProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
        ],
        child: MaterialApp(theme: AppTheme.dark, home: const ExerciseScreen()),
      ),
    );
    await tester.pump();

    final title = tester.widget<Text>(find.text('Your Progress', skipOffstage: false));
    expect(title.style?.color, AppColors.darkTextPrimary);
  });
}
