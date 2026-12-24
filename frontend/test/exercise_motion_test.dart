import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/data/exercise_data.dart';
import 'package:nutrix/data/exercise_motion.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/providers/workout_session_provider.dart';
import 'package:nutrix/screens/exercise_detail_screen.dart';
import 'package:nutrix/screens/workout_timer_screen.dart';
import 'package:nutrix/widgets/exercise_animation.dart';

import 'workout_session_provider_test.dart' show FakeTtsService;

void main() {
  tearDown(() => pickedMotionFigure.value = null);

  Exercise named(String name) => allExercises.firstWhere((e) => e.name == name);

  group('animation files', () {
    test('every exercise has an animation, in both figures and both views', () {
      for (final e in allExercises) {
        final slug = motionSlug(e.name);
        expect(slug, isNotNull, reason: e.name);
        for (final f in MotionFigure.values) {
          for (final v in MotionView.values) {
            expect(File(motionAsset(slug!, f, v)).existsSync(), isTrue, reason: '${e.name} $f $v');
          }
          expect(File(motionPosterAsset(slug!, f)).existsSync(), isTrue, reason: '${e.name} $f poster');
        }
      }
    });

    test('the list holds only real exercises', () {
      final names = allExercises.map((e) => e.name).toSet();
      expect(exerciseMotionSlugs.keys.toSet(), names);
    });

    test('both figure folders are declared in pubspec and the licence is kept', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('- assets/exercise_motion/male/'));
      expect(pubspec, contains('- assets/exercise_motion/female/'));
      expect(File('assets/exercise_motion/LICENSE-CC-BY-4.0.txt').existsSync(), isTrue);
      expect(exerciseMotionCreditsText, contains('CC BY 4.0'));
    });

    test('the figure follows the profile gender', () {
      expect(figureForGender('male'), MotionFigure.male);
      expect(figureForGender('female'), MotionFigure.female);
      expect(figureForGender('other'), MotionFigure.female);
      expect(figureForGender(null), MotionFigure.female);
    });
  });

  String shown(WidgetTester tester) => (tester.widget<Image>(find.byType(Image)).image as AssetImage).assetName;

  testWidgets('plays the animated picture, or a still one when the phone asks for no animations', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: ExerciseAnimation(slug: 'standard-push-ups', figure: MotionFigure.male)),
    );
    expect(shown(tester), motionAsset('standard-push-ups', MotionFigure.male, MotionView.side));

    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: ExerciseAnimation(slug: 'standard-push-ups', figure: MotionFigure.male),
        ),
      ),
    );
    expect(shown(tester), motionPosterAsset('standard-push-ups', MotionFigure.male));
  });

  Widget detail(String name, {String gender = 'female'}) {
    final profile = ProfileProvider();
    profile.updateSetupInfo(gender: gender, age: 28, activityLevel: 'light', goal: 'maintain_weight');
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ExerciseProvider()),
        ChangeNotifierProvider.value(value: profile),
      ],
      child: MaterialApp(home: ExerciseDetailScreen(exercise: named(name), queue: [named(name)], level: 'beginner')),
    );
  }

  testWidgets('the how-to screen shows the animation of the profile figure, with view and figure choices', (tester) async {
    await tester.pumpWidget(detail('Plank Hold', gender: 'male'));
    expect(find.byKey(const Key('exercise-motion')), findsOneWidget);
    expect(shown(tester), motionAsset('plank-hold', MotionFigure.male, MotionView.side));

    await tester.tap(find.byKey(const Key('motion-view-front')));
    await tester.pump();
    expect(shown(tester), motionAsset('plank-hold', MotionFigure.male, MotionView.front));

    await tester.tap(find.byKey(const Key('motion-figure-female')));
    await tester.pump();
    expect(shown(tester), motionAsset('plank-hold', MotionFigure.female, MotionView.front));
    expect(find.textContaining('CC BY'), findsNothing); // no licence line on the screen
  });

  testWidgets('the timer shows the movement, and the next one while resting', (tester) async {
    tester.view.physicalSize = const Size(320, 560);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final queue = [named('Bicycle Crunches'), named('Bird Dog')];
    final session = WorkoutSessionProvider(tts: FakeTtsService());
    await tester.pumpWidget(
      MaterialApp(home: WorkoutTimerScreen(queue: queue, level: 'beginner', sessionProvider: session)),
    );
    String slug() => tester.widget<ExerciseAnimation>(find.byType(ExerciseAnimation)).slug;

    for (var i = 0; i < 3; i++) {
      session.tick(); // "get ready"
    }
    await tester.pump();
    expect(slug(), 'bicycle-crunches');
    expect(tester.takeException(), isNull);

    void finishSet() {
      while (!session.canFinishSet) {
        session.tick();
      }
      session.finishSet();
    }

    for (var set = 1; set < 3; set++) {
      finishSet();
      await tester.pump();
      expect(slug(), 'bicycle-crunches');
      session.skipRest();
    }
    finishSet(); // last set: resting before Bird Dog
    await tester.pump();
    expect(slug(), 'bird-dog');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
