import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nutrix/models/manual_food.dart';
import 'package:nutrix/screens/confirm_log_screen.dart';
import 'package:nutrix/screens/manual_log_screen.dart';
import 'package:nutrix/theme/app_colors.dart';
import 'package:nutrix/theme/app_theme.dart';

import 'support/fake_food_service.dart';
import 'support/fake_meal_service.dart';
import 'support/fake_portion_preferences.dart';
import 'support/fake_token_storage.dart';

/// WCAG contrast between two opaque colors.
double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05;
  final y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

/// The protein / carbs / fats numbers were white on a pale green box in dark
/// mode, so they could not be read.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final screens = <String, (String, Widget Function())>{
    'Confirm & Log': (
      'Total Nutrients Estimated',
      () => ConfirmLogScreen(
        mealService: fakeMealService(),
        tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
        foodService: fakeFoodService(),
      ),
    ),
    'Log Manually': (
      'Meal Total',
      () => ManualLogScreen(
        initialFood: const ManualFood(
          dishName: 'Test Bar',
          urduName: 'Test Bar',
          calories: 420,
          carbs: 60,
          protein: 6.5,
          fats: 2,
          source: 'Test',
        ),
        mealService: fakeMealService(),
        tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
        foodService: fakeFoodService(),
        portionPreferences: FakePortionPreferences(),
      ),
    ),
  };

  for (final MapEntry(key: name, value: (title, build)) in screens.entries) {
    for (final dark in [true, false]) {
      testWidgets('$name totals box is readable, ${dark ? 'dark' : 'light'}', (tester) async {
        tester.view.physicalSize = const Size(420, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(theme: dark ? AppTheme.dark : AppTheme.light, home: build()));
        await tester.pumpAndSettle();

        final box = find.ancestor(of: find.text(title), matching: find.byType(Container)).first;
        final background =
            (tester.widget<Container>(box).decoration! as BoxDecoration).color!;
        if (!dark) expect(background, AppColors.primaryLight);

        final texts = tester.widgetList<Text>(find.descendant(of: box, matching: find.byType(Text)));
        expect(texts, hasLength(8)); // title, kcal, 3 numbers, 3 labels
        for (final text in texts) {
          final isNumber = text.data!.startsWith(RegExp(r'\d'));
          if (!isNumber && !dark) continue; // light mode is unchanged
          expect(
            _contrast(text.style!.color!, background),
            greaterThan(isNumber ? 4.2 : 3),
            reason: text.data,
          );
        }
      });
    }
  }
}
