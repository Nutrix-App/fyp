import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/data/exercise_data.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/screens/exercise_detail_screen.dart';
import 'package:nutrix/screens/exercise_library_screen.dart';

void main() {
  Future<void> pump(WidgetTester tester, {Size size = const Size(390, 844), ThemeData? theme}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ExerciseProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
        ],
        child: MaterialApp(
          theme: theme,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute<void>(builder: (_) => const ExerciseLibraryScreen())),
                  child: const Text('Open library'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open library'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the header, filters and a picture grid', (tester) async {
    await pump(tester);

    expect(find.text('Exercise Library'), findsOneWidget);
    expect(find.text('${allExercises.length} exercises, all at home, no equipment'), findsOneWidget);
    expect(find.text('${allExercises.length} exercises'), findsOneWidget);
    expect(find.byKey(const Key('part-all')), findsOneWidget);
    expect(find.byKey(const Key('goal-build_muscle')), findsOneWidget);

    final first = allExercises.first;
    expect(find.byKey(Key('library-${first.id}')), findsOneWidget);
    expect(find.text(first.duration), findsWidgets);
    expect(find.text(levelLabels[first.level]!), findsWidgets);
    // A picture (the animation's still) for the exercise.
    expect(
      find.descendant(of: find.byKey(Key('library-${first.id}')), matching: find.byType(Image)),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('body part and goal filters narrow the grid, All brings everything back', (tester) async {
    await pump(tester);

    await tester.ensureVisible(find.byKey(const Key('part-legs')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('part-legs')));
    await tester.pumpAndSettle();
    final legs = allExercises.where((e) => e.bodyPart == 'legs').toList();
    expect(find.text('${legs.length} exercises'), findsOneWidget);
    expect(find.byKey(Key('library-${legs.first.id}')), findsOneWidget);

    await tester.tap(find.byKey(const Key('goal-build_muscle')));
    await tester.pumpAndSettle();
    final both = legs.where((e) => exercisesForGoal('build_muscle').contains(e)).length;
    expect(find.textContaining(RegExp('^$both exercises?\$')), findsOneWidget);

    await tester.tap(find.byKey(const Key('goal-all')));
    await tester.ensureVisible(find.byKey(const Key('part-all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('part-all')));
    await tester.pumpAndSettle();
    expect(find.text('${allExercises.length} exercises'), findsOneWidget);
  });

  testWidgets('tapping a picture opens how to do it; Back returns', (tester) async {
    await pump(tester);
    final first = allExercises.first;

    await tester.tap(find.byKey(Key('library-${first.id}')));
    await tester.pumpAndSettle();
    expect(find.byType(ExerciseDetailScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ExerciseLibraryScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(ExerciseLibraryScreen), findsNothing);
  });

  testWidgets('two columns on a phone, more on a wide window', (tester) async {
    double tileWidth() => tester.getSize(find.byKey(Key('library-${allExercises.first.id}'))).width;
    await pump(tester);
    expect(tileWidth(), closeTo((390 - 40 - 14) / 2, 1));
    await tester.pumpWidget(const SizedBox());
    await pump(tester, size: const Size(1200, 900));
    expect(tileWidth(), lessThan(240));
  });

  for (final size in const [Size(320, 640), Size(390, 844), Size(1200, 900)]) {
    testWidgets('fits without overflow at ${size.width.toInt()}px, light and dark', (tester) async {
      await pump(tester, size: size);
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await pump(
        tester,
        size: size,
        theme: ThemeData(brightness: Brightness.dark),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
