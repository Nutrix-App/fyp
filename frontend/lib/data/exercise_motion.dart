/// The animated demonstrations of the exercises (assets/exercise_motion/, made
/// by the NutriX team, see CREDITS.md there). Every exercise has one, in a male
/// and a female figure, seen from the side and from the front.
library;

import 'package:flutter/foundation.dart' show ValueNotifier;

enum MotionFigure { male, female }

/// The figure the user picked on an exercise's how-to screen (Male / Female),
/// for the rest of the session: the animations and the coach's voice follow
/// it. Null = the one for their profile. Cleared on sign-out.
final ValueNotifier<MotionFigure?> pickedMotionFigure = ValueNotifier(null);

enum MotionView { side, front }

/// The figure that goes with the gender saved in the profile ('male', 'female'
/// or 'other'). The profile has no third figure, so 'other' gets the female one.
MotionFigure figureForGender(String? gender) => gender == 'male' ? MotionFigure.male : MotionFigure.female;

/// Exercise name -> folder name. Some exercises share one movement (the two
/// push-up variants called Decline Push-Ups, the burpees, the jump squats).
const exerciseMotionSlugs = <String, String>{
  'Plank Hold': 'plank-hold',
  'Crunches': 'crunches',
  'Dead Bug': 'dead-bug',
  'Bicycle Crunches': 'bicycle-crunches',
  'Russian Twists': 'russian-twists',
  'Plank Shoulder Taps': 'plank-shoulder-taps',
  'Leg Raises': 'leg-raises',
  'V-Ups': 'v-ups',
  'Arm Circles': 'arm-circles',
  'Tricep Dips': 'tricep-dips',
  'Isometric Bicep Hold': 'isometric-bicep-hold',
  'Diamond Push-Ups': 'diamond-push-ups',
  'Plank Up-Downs': 'plank-up-downs',
  'Tricep Push-Ups': 'tricep-push-ups',
  'Superman Arm Pulses': 'superman-arm-pulses',
  'Decline Push-Ups': 'decline-push-ups',
  'Knee Push-Ups': 'knee-push-ups',
  'Incline Push-Ups': 'incline-push-ups',
  'Chest Squeeze Isometric Press': 'chest-squeeze-isometric-press',
  'Standard Push-Ups': 'standard-push-ups',
  'Wide Push-Ups': 'wide-push-ups',
  'Push-Up to Side Plank': 'push-up-to-side-plank',
  'Decline Push-Ups (Chest)': 'decline-push-ups',
  'Push-Up Plus': 'push-up-plus',
  'Superman': 'superman',
  'Reverse Snow Angels': 'reverse-snow-angels',
  'Bird Dog': 'bird-dog',
  'Prone Y-Raises': 'prone-y-raises',
  'Superman Pulses': 'superman-pulses',
  'Reverse Plank': 'reverse-plank',
  'Good Mornings (Bodyweight)': 'good-mornings',
  'Swimmers': 'swimmers',
  'Bodyweight Squats': 'bodyweight-squats',
  'Glute Bridges': 'glute-bridges',
  'Alternating Lunges': 'alternating-lunges',
  'Wall Sit': 'wall-sit',
  'Sumo Squats': 'sumo-squats',
  'Single-Leg Glute Bridge': 'single-leg-glute-bridge',
  'Bulgarian Split Squats': 'bulgarian-split-squats',
  'Jump Squats': 'jump-squats',
  'Front Arm Raises': 'front-arm-raises',
  'Lateral Arm Raises': 'lateral-arm-raises',
  'Shoulder Circles': 'shoulder-circles',
  'Plank Shoulder Taps (Shoulders)': 'plank-shoulder-taps',
  'Pike Push-Ups': 'pike-push-ups',
  'Y-T-W Raises': 'y-t-w-raises',
  'Wall Handstand Hold': 'wall-handstand-hold',
  'Pike Walk-Ups': 'pike-walk-ups',
  'Standing Hamstring Stretch': 'standing-hamstring-stretch',
  'Cat-Cow Stretch': 'cat-cow-stretch',
  'Child\'s Pose Stretch': 'childs-pose-stretch',
  'Hip Flexor Stretch': 'hip-flexor-stretch',
  'Squat to Overhead Reach': 'squat-to-overhead-reach',
  'Bodyweight Burpees (Full Body)': 'bodyweight-burpees',
  'Bear Crawl': 'bear-crawl',
  'Full-Body Stretch Flow': 'full-body-stretch-flow',
  'Jumping Jacks': 'jumping-jacks',
  'Marching in Place': 'marching-in-place',
  'High Knees': 'high-knees',
  'Standing Toe Taps': 'standing-toe-taps',
  'Butt Kicks': 'butt-kicks',
  'Step Touch': 'step-touch',
  'Burpees': 'bodyweight-burpees',
  'Squat Jumps': 'jump-squats',
};

/// Help & Support -> Credits.
const exerciseMotionCreditsText = '''
## Exercise animations
Made by the NutriX team with Blender and our own scripts: the movements, poses,
clothes, studio and renders are our own work. No motion capture and no
third-party animation is used.

Licence: Creative Commons Attribution 4.0 International (CC BY 4.0)
creativecommons.org/licenses/by/4.0/

The human figures are built from MakeHuman / MPFB assets (base mesh, skeleton,
skin, eyes, eyebrows, hair and shoes), released under CC0 1.0.
github.com/makehumancommunity/mpfb2
''';

String? motionSlug(String exerciseName) => exerciseMotionSlugs[exerciseName];

String _file(String slug, MotionFigure figure, String kind) => 'assets/exercise_motion/${figure.name}/${slug}_$kind.webp';

/// The animated picture of [slug].
String motionAsset(String slug, MotionFigure figure, MotionView view) => _file(slug, figure, view.name);

/// A still picture of the start position.
String motionPosterAsset(String slug, MotionFigure figure) => _file(slug, figure, 'poster');
