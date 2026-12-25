// Real phones keep a strip at the top (status bar / notch) and at the bottom
// (gesture bar). These tests give the screen an iPhone-like 47 px top and
// 34 px bottom inset and check that nothing the user taps or reads sits in
// those strips.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:nutrix/data/exercise_data.dart';
import 'package:nutrix/providers/chat_provider.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/insights_provider.dart';
import 'package:nutrix/providers/reminders_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/providers/workout_session_provider.dart';
import 'package:nutrix/screens/confirm_log_screen.dart';
import 'package:nutrix/screens/insights_screen.dart';
import 'package:nutrix/screens/manual_log_screen.dart';
import 'package:nutrix/screens/reminders_screen.dart';
import 'package:nutrix/screens/onboarding_screen.dart';
import 'package:nutrix/screens/workout_timer_screen.dart';
import 'package:nutrix/widgets/chat_sheet.dart';
import 'support/fake_chat_service.dart';
import 'support/fake_food_service.dart';
import 'support/fake_insights_service.dart';
import 'support/fake_meal_service.dart';
import 'support/fake_token_storage.dart';
import 'workout_session_provider_test.dart' show FakeTtsService;
import 'package:nutrix/widgets/page_header.dart';

const _size = Size(390, 844);
const _top = 47.0;
const _bottom = 34.0;

/// The area inside the screen's SafeArea (what the screen draws its content in).
Rect _safeContent(WidgetTester tester) =>
    tester.getRect(find.descendant(of: find.byType(SafeArea).first, matching: find.byType(MediaQuery)).first);

void main() {
  void usePhone(WidgetTester tester) {
    tester.view.physicalSize = _size * 3;
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: _top * 3, bottom: _bottom * 3);
    tester.view.viewPadding = const FakeViewPadding(top: _top * 3, bottom: _bottom * 3);
    addTearDown(tester.view.reset);
  }

  /// Every button, icon button and text field that is on screen is clear of
  /// the status bar and the gesture bar.
  void expectClearOfInsets(WidgetTester tester) {
    final controls = [
      ...find.byWidgetPredicate((w) => w is ButtonStyleButton || w is IconButton || w is CircleBackButton || w is TextField).evaluate(),
    ];
    expect(controls, isNotEmpty);
    for (final element in controls) {
      final box = element.renderObject! as RenderBox;
      if (!box.hasSize || !box.attached) continue;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      if (rect.bottom <= 0 || rect.top >= _size.height) continue; // scrolled off screen
      expect(rect.top, greaterThanOrEqualTo(_top), reason: '${element.widget.runtimeType} under the status bar');
      expect(
        rect.bottom,
        lessThanOrEqualTo(_size.height - _bottom),
        reason: '${element.widget.runtimeType} under the gesture bar',
      );
    }
  }

  testWidgets('NutriBot chat: header and X below the notch', (tester) async {
    usePhone(tester);
    final chat = ChatProvider(
      service: fakeChatService(),
      tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<ChatProvider>.value(
        value: chat,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(onPressed: () => showChatSheet(context), child: const Text('Open chat')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open chat'));
    await tester.pumpAndSettle();

    final title = tester.getRect(find.byKey(const Key('chatSheetTitle')));
    expect(title.top, greaterThan(_top));
    expect(tester.getRect(find.byIcon(Icons.close_rounded)).top, greaterThan(_top));
    // The message box sits above the bottom bar and the gesture bar, with
    // no extra empty strip under it inside the card.
    final input = tester.getRect(find.byType(TextField));
    expect(input.bottom, lessThan(_size.height - _bottom - 76));
    expect(input.bottom, greaterThan(_size.height - _bottom - 76 - 24 - 80));
  });

  testWidgets('NutriBot chat: the message box stays above the keyboard', (tester) async {
    usePhone(tester);
    const keyboard = 300.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboard * 3);
    final chat = ChatProvider(
      service: fakeChatService(),
      tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<ChatProvider>.value(
        value: chat,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              resizeToAvoidBottomInset: false,
              body: Center(
                child: TextButton(onPressed: () => showChatSheet(context), child: const Text('Open chat')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open chat'));
    await tester.pumpAndSettle();

    final input = tester.getRect(find.byType(TextField));
    expect(input.bottom, lessThanOrEqualTo(_size.height - keyboard));
    expect(tester.getRect(find.byKey(const Key('chatSheetTitle'))).top, greaterThan(_top));
  });

  testWidgets('Confirm & Log: back button below the notch, last button above the gesture bar', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: ConfirmLogScreen(
          mealService: fakeMealService(),
          tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
          foodService: fakeFoodService(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byIcon(Icons.arrow_back_rounded)).top, greaterThanOrEqualTo(_top));

    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    final confirm = tester.getRect(
      find.ancestor(of: find.text('Confirm & Log'), matching: find.byType(ElevatedButton)),
    );
    expect(confirm.bottom, lessThanOrEqualTo(_size.height - _bottom));
  });

  testWidgets('Onboarding: Skip, dots and Next clear of both strips', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(const MaterialApp(home: OnboardingScreen()));
    await tester.pump(const Duration(milliseconds: 500));
    expectClearOfInsets(tester);
  });

  testWidgets('Workout timer: X, Done Set and Pause clear of both strips', (tester) async {
    usePhone(tester);
    final session = WorkoutSessionProvider(tts: FakeTtsService());
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ExerciseProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
        ],
        child: MaterialApp(
          home: WorkoutTimerScreen(queue: allExercises.take(2).toList(), level: 'beginner', sessionProvider: session),
        ),
      ),
    );
    while (session.phase == WorkoutPhase.ready) {
      session.tick();
    }
    await tester.pump();
    expectClearOfInsets(tester);
    await tester.pumpWidget(const SizedBox()); // stop the timer
  });

  testWidgets('Manual Log: back, search and bottom clear of both strips', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: ManualLogScreen(
          foodService: fakeFoodService(),
          mealService: fakeMealService(),
          tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expectClearOfInsets(tester);
    expect(_safeContent(tester).bottom, lessThanOrEqualTo(_size.height - _bottom));
  });

  testWidgets('Reminders: header and list clear of the status bar', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => HistoryProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => RemindersProvider()),
        ],
        child: const MaterialApp(home: RemindersScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expectClearOfInsets(tester);
  });

  testWidgets('Insights list: back arrow and the end of the list clear of both strips', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => InsightsProvider(service: fakeInsightsService(), tokenStorage: FakeTokenStorage()..savedToken = 't'),
        child: const MaterialApp(home: InsightsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expectClearOfInsets(tester);
    expect(_safeContent(tester).bottom, lessThanOrEqualTo(_size.height - _bottom));
  });
}
