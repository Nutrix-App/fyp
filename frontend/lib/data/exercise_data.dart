/// No-equipment home-workout exercise library — all hardcoded/local (no
/// backend/API, per task spec), modeled after "Home Workout — No
/// Equipment"-style apps. Selection/programming choices below are grounded
/// in general ACSM (American College of Sports Medicine) exercise
/// guidelines rather than invented arbitrarily:
///  - Compound, multi-joint bodyweight movements (push-ups, squats,
///    lunges, dips) are prioritized for `build_muscle` — ACSM resistance-
///    training guidance favors compound lifts for hypertrophy/strength.
///  - `burn_fat`-tagged exercises are higher-rep/shorter-rest, cardio-
///    dominant moves (jumping jacks, burpees, mountain climbers, high
///    knees) — consistent with HIIT work:rest ratios used for fat-loss
///    programming.
///  - [Exercise.lowImpact] flags exercises with no jumping/plyometric
///    loading. Every jump-based move here has at least one paired
///    low-impact alternative in the same body-part list (e.g. Jumping
///    Jacks -> Marching in Place) — ACSM recommends reduced-impact
///    options for older adults / joint-sensitive populations.
///  - No exercise here is gender-restricted (bodyweight training
///    recommendations are not gender-specific per ACSM) — gender only
///    influences which body-part *emphasis* gets weighted higher during
///    personalization (see lib/utils/exercise_personalization.dart), not
///    which individual exercises are available.
library;

import 'package:flutter/material.dart';

const kBodyParts = <String>[
  'abs',
  'arms',
  'chest',
  'back',
  'legs',
  'shoulders',
  'full_body',
  'cardio',
];

const kLevels = <String>['beginner', 'intermediate', 'advanced'];

/// `all` matches any goal filter — used for exercises that fit any
/// programming style (e.g. mobility/stretch work).
const kGoals = <String>['burn_fat', 'build_muscle', 'keep_fit', 'all'];

const Map<String, String> bodyPartLabels = {
  'abs': 'Abs & Core',
  'arms': 'Arms',
  'chest': 'Chest',
  'back': 'Back',
  'legs': 'Legs & Glutes',
  'shoulders': 'Shoulders',
  'full_body': 'Full Body',
  'cardio': 'Cardio',
};

const Map<String, IconData> bodyPartIcons = {
  'abs': Icons.grid_view_rounded,
  'arms': Icons.fitness_center_rounded,
  'chest': Icons.shield_rounded,
  'back': Icons.rowing_rounded,
  'legs': Icons.directions_walk_rounded,
  'shoulders': Icons.accessibility_new_rounded,
  'full_body': Icons.self_improvement_rounded,
  'cardio': Icons.monitor_heart_rounded,
};

const Map<String, String> levelLabels = {
  'beginner': 'Beginner',
  'intermediate': 'Intermediate',
  'advanced': 'Advanced',
};

const Map<String, String> goalLabels = {
  'burn_fat': 'Burn Fat',
  'build_muscle': 'Build Muscle',
  'keep_fit': 'Keep Fit',
  'all': 'All',
};

const Map<String, String> goalEmoji = {'burn_fat': '🔥', 'build_muscle': '💪', 'keep_fit': '🏃'};

/// Rotating messages shown (and optionally spoken) during a work interval.
const motivationalMessages = <String>[
  "You're doing great! Keep going!",
  'Almost there! Push through!',
  "Strong work! Don't stop now!",
  "Feel the burn! You've got this!",
  'Halfway there! Stay focused!',
];

class Exercise {
  const Exercise({
    required this.name,
    required this.bodyPart,
    required this.level,
    required this.duration,
    this.rest = '20 sec',
    required this.instructions,
    required this.commonMistakes,
    required this.musclesWorked,
    required this.goal,
    this.suitableGender = const ['all'],
    this.minAge = 13,
    this.maxAge = 99,
    this.lowImpact = true,
  });

  final String name;
  final String bodyPart; // one of [kBodyParts]
  final String level; // one of [kLevels]
  final String duration; // e.g. "30 sec" or "12 reps"
  final String rest; // e.g. "20 sec"
  final List<String> instructions;
  final List<String> commonMistakes;
  final List<String> musclesWorked;
  final String goal; // one of [kGoals]
  final List<String> suitableGender; // ['male','female','all']
  final int minAge;
  final int maxAge;

  /// No jumping/plyometric loading — safe joint-friendly option (ACSM
  /// low-impact recommendation for age 40+ / joint-sensitive users).
  final bool lowImpact;

  /// Stable identifier derived from [name] — used to reference this
  /// exercise from saved custom plans / challenge-day plans without
  /// needing a separately-maintained id field.
  String get id => name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');

  bool suitableForAge(int age) => age >= minAge && age <= maxAge;
}

// ---------------------------------------------------------------------------
// ABS & CORE
// ---------------------------------------------------------------------------
const _abs = <Exercise>[
  Exercise(
    name: 'Plank Hold',
    bodyPart: 'abs',
    level: 'beginner',
    duration: '30 sec',
    goal: 'keep_fit',
    instructions: [
      'Start face-down, then prop up onto forearms and toes.',
      'Keep elbows directly under shoulders.',
      'Squeeze glutes and abs to keep hips level with shoulders.',
      'Hold, breathing steadily, without letting hips sag or pike.',
    ],
    commonMistakes: ['Letting the hips sag toward the floor', 'Holding your breath'],
    musclesWorked: ['Rectus abdominis', 'Transverse abdominis', 'Shoulders'],
  ),
  Exercise(
    name: 'Crunches',
    bodyPart: 'abs',
    level: 'beginner',
    duration: '15 reps',
    goal: 'build_muscle',
    instructions: [
      'Lie on your back, knees bent, feet flat on the floor.',
      'Place hands lightly behind your head.',
      'Curl your shoulders up and forward, exhaling as you lift.',
      'Lower back down with control.',
    ],
    commonMistakes: ['Pulling on the neck with your hands', 'Using momentum instead of the abs'],
    musclesWorked: ['Rectus abdominis'],
  ),
  Exercise(
    name: 'Dead Bug',
    bodyPart: 'abs',
    level: 'beginner',
    duration: '12 reps',
    goal: 'keep_fit',
    instructions: [
      'Lie on your back with arms reaching to the ceiling, knees bent 90°.',
      'Slowly lower your right arm and left leg toward the floor.',
      'Keep your lower back pressed into the floor the whole time.',
      'Return to start and repeat on the opposite side.',
    ],
    commonMistakes: ['Letting the lower back arch off the floor', 'Rushing the movement'],
    musclesWorked: ['Deep core stabilizers', 'Rectus abdominis'],
  ),
  Exercise(
    name: 'Bicycle Crunches',
    bodyPart: 'abs',
    level: 'intermediate',
    duration: '20 reps',
    goal: 'burn_fat',
    instructions: [
      'Lie on your back, hands behind your head, knees lifted to tabletop.',
      'Bring your right elbow toward your left knee while extending the right leg.',
      'Switch sides in a smooth pedaling motion.',
      'Keep the movement controlled, not rushed.',
    ],
    commonMistakes: ['Yanking the head/neck with the hands', 'Going too fast to stay controlled'],
    musclesWorked: ['Obliques', 'Rectus abdominis'],
  ),
  Exercise(
    name: 'Russian Twists',
    bodyPart: 'abs',
    level: 'intermediate',
    duration: '20 reps',
    goal: 'build_muscle',
    instructions: [
      'Sit with knees bent, lean back slightly to balance on your sit bones.',
      'Clasp your hands together in front of your chest.',
      'Rotate your torso to tap the floor on one side, then the other.',
      'Keep your chest up and core braced throughout.',
    ],
    commonMistakes: ['Rounding the back', 'Moving only the arms instead of rotating the torso'],
    musclesWorked: ['Obliques', 'Rectus abdominis'],
  ),
  Exercise(
    name: 'Plank Shoulder Taps',
    bodyPart: 'abs',
    level: 'intermediate',
    duration: '30 sec',
    goal: 'keep_fit',
    instructions: [
      'Start in a high plank with hands under shoulders.',
      'Tap your right hand to your left shoulder, then return it to the floor.',
      'Repeat with the left hand to the right shoulder.',
      'Keep hips as still and level as possible throughout.',
    ],
    commonMistakes: ['Letting the hips rock side to side', 'Feet too close together for stability'],
    musclesWorked: ['Rectus abdominis', 'Obliques', 'Shoulders'],
  ),
  Exercise(
    name: 'Leg Raises',
    bodyPart: 'abs',
    level: 'advanced',
    duration: '15 reps',
    rest: '15 sec',
    goal: 'build_muscle',
    instructions: [
      'Lie flat on your back, legs straight, hands by your sides or under hips.',
      'Keeping legs straight, raise them to vertical.',
      'Lower them back down slowly without touching the floor.',
      'Repeat, keeping the lower back pressed down.',
    ],
    commonMistakes: ['Letting the lower back arch up off the floor', 'Using momentum/swinging'],
    musclesWorked: ['Lower rectus abdominis', 'Hip flexors'],
  ),
  Exercise(
    name: 'V-Ups',
    bodyPart: 'abs',
    level: 'advanced',
    duration: '15 reps',
    rest: '15 sec',
    goal: 'build_muscle',
    instructions: [
      'Lie flat, arms extended overhead, legs straight.',
      'Simultaneously lift your legs and torso, reaching hands toward your toes.',
      'Form a "V" shape at the top, balancing on your sit bones briefly.',
      'Lower back down with control and repeat.',
    ],
    commonMistakes: ['Bending the knees to fake the range of motion', 'Jerking up using momentum'],
    musclesWorked: ['Rectus abdominis', 'Hip flexors'],
  ),
];

// ---------------------------------------------------------------------------
// ARMS
// ---------------------------------------------------------------------------
const _arms = <Exercise>[
  Exercise(
    name: 'Arm Circles',
    bodyPart: 'arms',
    level: 'beginner',
    duration: '30 sec',
    goal: 'keep_fit',
    instructions: [
      'Stand tall, extend both arms straight out to the sides.',
      'Make small, controlled circles forward for half the time.',
      'Reverse direction for the remaining half.',
      'Keep arms at shoulder height throughout.',
    ],
    commonMistakes: ['Letting arms drop below shoulder height', 'Circles too large/uncontrolled'],
    musclesWorked: ['Deltoids', 'Biceps', 'Triceps'],
  ),
  Exercise(
    name: 'Tricep Dips',
    bodyPart: 'arms',
    level: 'beginner',
    duration: '12 reps',
    goal: 'build_muscle',
    instructions: [
      'Sit on the edge of a sturdy chair or step, hands beside your hips.',
      'Slide your hips off the edge, legs extended or bent.',
      'Bend your elbows to lower your body straight down.',
      'Push back up through your palms to straighten your arms.',
    ],
    commonMistakes: ['Flaring elbows outward', 'Letting shoulders shrug up toward the ears'],
    musclesWorked: ['Triceps', 'Shoulders'],
  ),
  Exercise(
    name: 'Isometric Bicep Hold',
    bodyPart: 'arms',
    level: 'beginner',
    duration: '30 sec',
    goal: 'keep_fit',
    instructions: [
      'Make a fist and bend one elbow to about 90°.',
      'Push your fist against your other hand to create resistance.',
      'Hold the tension steadily for the full duration.',
      'Switch arms and repeat.',
    ],
    commonMistakes: ['Applying inconsistent pressure', 'Holding your breath during the hold'],
    musclesWorked: ['Biceps'],
  ),
  Exercise(
    name: 'Diamond Push-Ups',
    bodyPart: 'arms',
    level: 'intermediate',
    duration: '10 reps',
    goal: 'build_muscle',
    instructions: [
      'Start in a push-up position with hands together forming a diamond shape.',
      'Keep elbows close to your body as you lower your chest toward your hands.',
      'Push back up to full extension.',
      'Keep your body in a straight line throughout.',
    ],
    commonMistakes: ['Letting the hips sag', 'Flaring elbows wide instead of tucking them'],
    musclesWorked: ['Triceps', 'Chest'],
  ),
  Exercise(
    name: 'Plank Up-Downs',
    bodyPart: 'arms',
    level: 'intermediate',
    duration: '12 reps',
    goal: 'build_muscle',
    instructions: [
      'Start in a forearm plank.',
      'Push up onto one hand at a time to reach a high plank.',
      'Lower back down onto forearms one arm at a time.',
      'Keep hips stable and avoid rocking side to side.',
    ],
    commonMistakes: ['Rocking the hips side to side', 'Rushing through the transitions'],
    musclesWorked: ['Triceps', 'Shoulders', 'Core'],
  ),
  Exercise(
    name: 'Tricep Push-Ups',
    bodyPart: 'arms',
    level: 'intermediate',
    duration: '10 reps',
    goal: 'build_muscle',
    instructions: [
      'Start in a push-up position with hands slightly closer than shoulder-width.',
      'Keep elbows tracking backward (close to the ribs), not out to the sides.',
      'Lower your chest toward the floor, then press back up.',
      'Keep your core braced the whole rep.',
    ],
    commonMistakes: ['Elbows flaring outward', 'Sagging hips'],
    musclesWorked: ['Triceps', 'Chest'],
  ),
  Exercise(
    name: 'Superman Arm Pulses',
    bodyPart: 'arms',
    level: 'intermediate',
    duration: '20 reps',
    goal: 'keep_fit',
    instructions: [
      'Lie face-down with arms extended overhead.',
      'Lift your chest and arms slightly off the floor.',
      'Pulse your arms up and down in small movements.',
      'Keep your neck neutral, looking at the floor.',
    ],
    commonMistakes: ['Craning the neck upward', 'Pulsing with too large a range'],
    musclesWorked: ['Rear deltoids', 'Upper back', 'Arms'],
  ),
  Exercise(
    name: 'Decline Push-Ups',
    bodyPart: 'arms',
    level: 'advanced',
    duration: '12 reps',
    rest: '15 sec',
    goal: 'build_muscle',
    instructions: [
      'Place feet up on a sturdy chair or step, hands on the floor.',
      'Lower your chest toward the floor with elbows at about 45°.',
      'Push back up to full arm extension.',
      'Keep hips in line with your shoulders and heels.',
    ],
    commonMistakes: ['Letting hips sag or pike up', 'Not controlling the descent'],
    musclesWorked: ['Triceps', 'Shoulders', 'Upper chest'],
  ),
];

// ---------------------------------------------------------------------------
// CHEST
// ---------------------------------------------------------------------------
const _chest = <Exercise>[
  Exercise(
    name: 'Knee Push-Ups',
    bodyPart: 'chest',
    level: 'beginner',
    duration: '12 reps',
    goal: 'build_muscle',
    instructions: [
      'Start on hands and knees, hands slightly wider than shoulders.',
      'Keep a straight line from head to knees.',
      'Lower your chest toward the floor, elbows at about 45°.',
      'Push back up to the start position.',
    ],
    commonMistakes: ['Letting the hips sag', 'Only partial range of motion'],
    musclesWorked: ['Pectorals', 'Triceps', 'Shoulders'],
  ),
  Exercise(
    name: 'Incline Push-Ups',
    bodyPart: 'chest',
    level: 'beginner',
    duration: '12 reps',
    goal: 'build_muscle',
    instructions: [
      'Place both hands on a sturdy elevated surface (step, sofa arm, counter).',
      'Walk feet back so your body forms a straight line.',
      'Lower your chest toward the surface, then press back up.',
      'Keep your core braced throughout.',
    ],
    commonMistakes: ['Letting the hips drop', 'Using a surface that isn\'t stable'],
    musclesWorked: ['Pectorals', 'Triceps', 'Shoulders'],
  ),
  Exercise(
    name: 'Chest Squeeze Isometric Press',
    bodyPart: 'chest',
    level: 'beginner',
    duration: '30 sec',
    goal: 'keep_fit',
    instructions: [
      'Stand tall, press your palms together at chest height.',
      'Push your palms into each other as hard as you comfortably can.',
      'Hold the tension for the full duration, breathing steadily.',
      'Relax and repeat.',
    ],
    commonMistakes: ['Holding your breath', 'Letting elbows drop too low'],
    musclesWorked: ['Pectorals'],
  ),
  Exercise(
    name: 'Standard Push-Ups',
    bodyPart: 'chest',
    level: 'intermediate',
    duration: '12 reps',
    goal: 'build_muscle',
    instructions: [
      'Start in a high plank, hands slightly wider than shoulders.',
      'Keep your body in one straight line from head to heels.',
      'Lower your chest to just above the floor.',
      'Push back up to full arm extension.',
    ],
    commonMistakes: ['Sagging or piking the hips', 'Flaring elbows straight out to the sides'],
    musclesWorked: ['Pectorals', 'Triceps', 'Shoulders', 'Core'],
  ),
  Exercise(
    name: 'Wide Push-Ups',
    bodyPart: 'chest',
    level: 'intermediate',
    duration: '12 reps',
    goal: 'build_muscle',
    instructions: [
      'Start in a push-up position with hands well outside shoulder-width.',
      'Keep your body in a straight line as you lower down.',
      'Focus on driving through the chest as you press back up.',
      'Avoid letting elbows flare beyond a comfortable angle.',
    ],
    commonMistakes: ['Hands too wide causing shoulder strain', 'Incomplete range of motion'],
    musclesWorked: ['Pectorals (outer)', 'Shoulders'],
  ),
  Exercise(
    name: 'Push-Up to Side Plank',
    bodyPart: 'chest',
    level: 'intermediate',
    duration: '8 reps each side',
    goal: 'build_muscle',
    instructions: [
      'Perform one standard push-up.',
      'At the top, rotate into a side plank, reaching one arm to the ceiling.',
      'Return to the plank and repeat, alternating sides each rep.',
      'Keep the hips lifted throughout the side-plank portion.',
    ],
    commonMistakes: ['Letting hips sag in the side plank', 'Rushing the rotation'],
    musclesWorked: ['Pectorals', 'Obliques', 'Shoulders'],
  ),
  Exercise(
    name: 'Decline Push-Ups (Chest)',
    bodyPart: 'chest',
    level: 'advanced',
    duration: '10 reps',
    rest: '15 sec',
    goal: 'build_muscle',
    instructions: [
      'Place feet on a sturdy elevated surface, hands on the floor.',
      'Lower your chest toward the floor with control.',
      'Press back up to full extension.',
      'Keep your body rigid from shoulders to heels.',
    ],
    commonMistakes: ['Sagging hips', 'Surface not stable enough for the feet'],
    musclesWorked: ['Upper pectorals', 'Shoulders', 'Triceps'],
  ),
  Exercise(
    name: 'Push-Up Plus',
    bodyPart: 'chest',
    level: 'advanced',
    duration: '12 reps',
    rest: '15 sec',
    goal: 'build_muscle',
    instructions: [
      'Perform a standard push-up back to the top (arms straight).',
      'From there, push your upper back further up toward the ceiling ("plus" phase).',
      'Let your shoulder blades spread apart at the top.',
      'Lower back down and repeat.',
    ],
    commonMistakes: ['Skipping the "plus" protraction phase', 'Bending the elbows during the plus phase'],
    musclesWorked: ['Pectorals', 'Serratus anterior', 'Triceps'],
  ),
];

// ---------------------------------------------------------------------------
// BACK
// ---------------------------------------------------------------------------
const _back = <Exercise>[
  Exercise(
    name: 'Superman',
    bodyPart: 'back',
    level: 'beginner',
    duration: '30 sec',
    goal: 'keep_fit',
    instructions: [
      'Lie face-down, arms extended in front, legs straight.',
      'Simultaneously lift your arms, chest, and legs off the floor.',
      'Hold briefly at the top, squeezing your lower back and glutes.',
      'Lower back down with control.',
    ],
    commonMistakes: ['Craning the neck upward', 'Lifting with a jerky motion'],
    musclesWorked: ['Erector spinae', 'Glutes'],
  ),
  Exercise(
    name: 'Reverse Snow Angels',
    bodyPart: 'back',
    level: 'beginner',
    duration: '15 reps',
    goal: 'keep_fit',
    instructions: [
      'Lie face-down, arms by your sides, palms down.',
      'Lift your arms and chest slightly off the floor.',
      'Sweep your arms out and up overhead like a snow angel, then back down.',
      'Keep the lift small and controlled.',
    ],
    commonMistakes: ['Lifting the head too high, straining the neck', 'Sweeping arms too fast'],
    musclesWorked: ['Rear deltoids', 'Upper/mid back'],
  ),
  Exercise(
    name: 'Bird Dog',
    bodyPart: 'back',
    level: 'beginner',
    duration: '12 reps each side',
    goal: 'keep_fit',
    instructions: [
      'Start on hands and knees, back flat.',
      'Extend your right arm forward and left leg back simultaneously.',
      'Hold briefly, keeping your hips and shoulders square.',
      'Return and repeat on the opposite side.',
    ],
    commonMistakes: ['Letting the hips rotate open', 'Arching the lower back'],
    musclesWorked: ['Erector spinae', 'Glutes', 'Core'],
  ),
  Exercise(
    name: 'Prone Y-Raises',
    bodyPart: 'back',
    level: 'intermediate',
    duration: '15 reps',
    goal: 'build_muscle',
    instructions: [
      'Lie face-down, arms extended overhead in a "Y" shape.',
      'Lift your arms and chest slightly off the floor.',
      'Squeeze your shoulder blades down and together at the top.',
      'Lower with control and repeat.',
    ],
    commonMistakes: ['Shrugging shoulders up toward the ears', 'Using momentum to swing up'],
    musclesWorked: ['Lower trapezius', 'Rear deltoids'],
  ),
  Exercise(
    name: 'Superman Pulses',
    bodyPart: 'back',
    level: 'intermediate',
    duration: '20 reps',
    goal: 'build_muscle',
    instructions: [
      'Get into the Superman position (arms and legs extended, lifted).',
      'From the lifted position, pulse up a couple of inches and back down.',
      'Keep the range small and controlled.',
      'Keep breathing steadily throughout.',
    ],
    commonMistakes: ['Overextending the lower back', 'Pulsing too fast to stay controlled'],
    musclesWorked: ['Erector spinae', 'Glutes'],
  ),
  Exercise(
    name: 'Reverse Plank',
    bodyPart: 'back',
    level: 'intermediate',
    duration: '30 sec',
    goal: 'keep_fit',
    instructions: [
      'Sit with legs extended, hands on the floor behind your hips.',
      'Press through your hands and heels to lift your hips up.',
      'Form a straight line from shoulders to heels.',
      'Hold, keeping your chest open and shoulders down.',
    ],
    commonMistakes: ['Letting the hips drop', 'Shrugging shoulders toward the ears'],
    musclesWorked: ['Erector spinae', 'Glutes', 'Shoulders'],
  ),
  Exercise(
    name: 'Good Mornings (Bodyweight)',
    bodyPart: 'back',
    level: 'advanced',
    duration: '15 reps',
    rest: '15 sec',
    goal: 'build_muscle',
    instructions: [
      'Stand with feet hip-width apart, hands behind your head.',
      'Keeping a soft bend in the knees, hinge forward at the hips.',
      'Lower your torso until it\'s roughly parallel to the floor.',
      'Drive your hips forward to return to standing.',
    ],
    commonMistakes: ['Rounding the lower back instead of hinging', 'Bending the knees too much (turns it into a squat)'],
    musclesWorked: ['Erector spinae', 'Hamstrings', 'Glutes'],
  ),
  Exercise(
    name: 'Swimmers',
    bodyPart: 'back',
    level: 'advanced',
    duration: '30 sec',
    rest: '15 sec',
    goal: 'build_muscle',
    instructions: [
      'Lie face-down, arms extended overhead, legs straight.',
      'Lift opposite arm and leg (right arm, left leg) off the floor.',
      'Switch in a continuous, flutter-kick-like alternating motion.',
      'Keep your neck neutral throughout.',
    ],
    commonMistakes: ['Lifting the head to look forward', 'Moving too fast to keep the lifts controlled'],
    musclesWorked: ['Erector spinae', 'Glutes', 'Shoulders'],
  ),
];

// ---------------------------------------------------------------------------
// LEGS & GLUTES
// ---------------------------------------------------------------------------
const _legs = <Exercise>[
  Exercise(
    name: 'Bodyweight Squats',
    bodyPart: 'legs',
    level: 'beginner',
    duration: '15 reps',
    goal: 'build_muscle',
    instructions: [
      'Stand with feet shoulder-width apart, toes slightly turned out.',
      'Push your hips back and bend your knees to lower down.',
      'Go as low as comfortable, keeping your chest up.',
      'Drive through your heels to stand back up.',
    ],
    commonMistakes: ['Letting knees cave inward', 'Rounding the lower back'],
    musclesWorked: ['Quadriceps', 'Glutes', 'Hamstrings'],
  ),
  Exercise(
    name: 'Glute Bridges',
    bodyPart: 'legs',
    level: 'beginner',
    duration: '15 reps',
    goal: 'build_muscle',
    instructions: [
      'Lie on your back, knees bent, feet flat on the floor.',
      'Squeeze your glutes and lift your hips toward the ceiling.',
      'Hold briefly at the top, forming a straight line from knees to shoulders.',
      'Lower back down with control.',
    ],
    commonMistakes: ['Overarching the lower back at the top', 'Pushing through the toes instead of heels'],
    musclesWorked: ['Glutes', 'Hamstrings'],
  ),
  Exercise(
    name: 'Alternating Lunges',
    bodyPart: 'legs',
    level: 'beginner',
    duration: '12 reps each leg',
    goal: 'build_muscle',
    instructions: [
      'Stand tall, step one leg forward into a long stride.',
      'Bend both knees to about 90°, keeping your torso upright.',
      'Push through the front heel to return to standing.',
      'Alternate legs each rep.',
    ],
    commonMistakes: ['Letting the front knee travel past the toes excessively', 'Leaning the torso too far forward'],
    musclesWorked: ['Quadriceps', 'Glutes', 'Hamstrings'],
  ),
  Exercise(
    name: 'Wall Sit',
    bodyPart: 'legs',
    level: 'beginner',
    duration: '30 sec',
    goal: 'keep_fit',
    instructions: [
      'Stand with your back against a wall, feet shoulder-width apart.',
      'Slide down until your knees are bent at about 90°.',
      'Keep your back flat against the wall the whole time.',
      'Hold, breathing steadily.',
    ],
    commonMistakes: ['Knees not tracking over the ankles', 'Sliding too low or too high for a true 90°'],
    musclesWorked: ['Quadriceps', 'Glutes'],
  ),
  Exercise(
    name: 'Sumo Squats',
    bodyPart: 'legs',
    level: 'intermediate',
    duration: '15 reps',
    goal: 'build_muscle',
    instructions: [
      'Stand with feet wider than shoulder-width, toes turned out.',
      'Lower your hips straight down, tracking knees over toes.',
      'Keep your chest lifted throughout the descent.',
      'Drive through your heels to return to standing.',
    ],
    commonMistakes: ['Knees caving inward', 'Leaning the torso too far forward'],
    musclesWorked: ['Inner thighs (adductors)', 'Glutes', 'Quadriceps'],
  ),
  Exercise(
    name: 'Single-Leg Glute Bridge',
    bodyPart: 'legs',
    level: 'intermediate',
    duration: '12 reps each side',
    goal: 'build_muscle',
    instructions: [
      'Lie on your back, one knee bent with foot flat, other leg extended straight.',
      'Squeeze the glute of the grounded leg to lift your hips.',
      'Hold briefly at the top, keeping hips level.',
      'Lower down and repeat, then switch legs.',
    ],
    commonMistakes: ['Letting the hips tilt to one side', 'Overarching the lower back'],
    musclesWorked: ['Glutes', 'Hamstrings', 'Core'],
  ),
  Exercise(
    name: 'Bulgarian Split Squats',
    bodyPart: 'legs',
    level: 'advanced',
    duration: '10 reps each leg',
    rest: '15 sec',
    goal: 'build_muscle',
    instructions: [
      'Stand a couple feet in front of a sturdy chair, resting the top of one foot on the seat behind you.',
      'Lower your back knee toward the floor, front knee bending to 90°.',
      'Keep your torso mostly upright.',
      'Push through your front heel to return to standing.',
    ],
    commonMistakes: ['Front knee traveling too far past the toes', 'Losing balance from an unstable elevated surface'],
    musclesWorked: ['Quadriceps', 'Glutes', 'Hamstrings'],
  ),
  Exercise(
    name: 'Jump Squats',
    bodyPart: 'legs',
    level: 'advanced',
    duration: '15 reps',
    rest: '15 sec',
    goal: 'burn_fat',
    lowImpact: false,
    maxAge: 45,
    instructions: [
      'Start in a squat position, feet shoulder-width apart.',
      'Lower into a squat, then explosively jump straight up.',
      'Land softly back into the squat position, absorbing the impact through your knees.',
      'Immediately flow into the next rep.',
    ],
    commonMistakes: ['Landing stiff-legged instead of absorbing through the knees', 'Knees caving in on landing'],
    musclesWorked: ['Quadriceps', 'Glutes', 'Calves'],
  ),
];

// ---------------------------------------------------------------------------
// SHOULDERS
// ---------------------------------------------------------------------------
const _shoulders = <Exercise>[
  Exercise(
    name: 'Front Arm Raises',
    bodyPart: 'shoulders',
    level: 'beginner',
    duration: '15 reps',
    goal: 'keep_fit',
    instructions: [
      'Stand tall, arms by your sides.',
      'Raise both arms straight in front of you to shoulder height.',
      'Hold briefly, then lower with control.',
      'Keep a slight bend in the elbows throughout.',
    ],
    commonMistakes: ['Using momentum/swinging the arms up', 'Shrugging the shoulders up toward the ears'],
    musclesWorked: ['Anterior deltoids'],
  ),
  Exercise(
    name: 'Lateral Arm Raises',
    bodyPart: 'shoulders',
    level: 'beginner',
    duration: '15 reps',
    goal: 'keep_fit',
    instructions: [
      'Stand tall, arms by your sides.',
      'Raise both arms out to the sides until level with your shoulders.',
      'Hold briefly, then lower with control.',
      'Keep a slight bend in the elbows throughout.',
    ],
    commonMistakes: ['Raising the arms above shoulder height', 'Shrugging instead of lifting from the shoulder'],
    musclesWorked: ['Lateral deltoids'],
  ),
  Exercise(
    name: 'Shoulder Circles',
    bodyPart: 'shoulders',
    level: 'beginner',
    duration: '30 sec',
    goal: 'keep_fit',
    instructions: [
      'Stand tall with arms relaxed by your sides.',
      'Roll your shoulders in large circles forward for half the time.',
      'Reverse direction for the remaining half.',
      'Keep the motion slow and controlled.',
    ],
    commonMistakes: ['Circling too fast to feel the muscles working', 'Tensing the neck'],
    musclesWorked: ['Deltoids', 'Trapezius'],
  ),
  Exercise(
    name: 'Plank Shoulder Taps (Shoulders)',
    bodyPart: 'shoulders',
    level: 'intermediate',
    duration: '30 sec',
    goal: 'keep_fit',
    instructions: [
      'Start in a high plank, hands under shoulders, feet wide for stability.',
      'Tap your right hand to your left shoulder.',
      'Return it to the floor and tap the left hand to the right shoulder.',
      'Keep your hips as still as possible.',
    ],
    commonMistakes: ['Hips rocking side to side', 'Feet too close together'],
    musclesWorked: ['Deltoids', 'Core'],
  ),
  Exercise(
    name: 'Pike Push-Ups',
    bodyPart: 'shoulders',
    level: 'intermediate',
    duration: '10 reps',
    goal: 'build_muscle',
    instructions: [
      'Start in a downward-dog-like position, hips high, hands and feet on the floor.',
      'Bend your elbows to lower the top of your head toward the floor.',
      'Keep your hips high throughout the movement.',
      'Push back up through your hands to the start.',
    ],
    commonMistakes: ['Letting the hips drop during the descent', 'Lowering too far without shoulder mobility to support it'],
    musclesWorked: ['Deltoids', 'Triceps', 'Upper chest'],
  ),
  Exercise(
    name: 'Y-T-W Raises',
    bodyPart: 'shoulders',
    level: 'intermediate',
    duration: '12 reps each',
    goal: 'build_muscle',
    instructions: [
      'Lie face-down, arms extended in a "Y" shape; raise and lower.',
      'Move arms out to a "T" shape at shoulder height; raise and lower.',
      'Bend elbows to a "W" shape, squeezing shoulder blades; raise and lower.',
      'Keep the lift small and controlled through each letter.',
    ],
    commonMistakes: ['Using momentum instead of controlled lifts', 'Shrugging the shoulders up'],
    musclesWorked: ['Rear deltoids', 'Rotator cuff', 'Trapezius'],
  ),
  Exercise(
    name: 'Wall Handstand Hold',
    bodyPart: 'shoulders',
    level: 'advanced',
    duration: '20 sec',
    rest: '25 sec',
    goal: 'build_muscle',
    instructions: [
      'Place hands on the floor a foot or two from a wall, facing away from it.',
      'Kick up one leg at a time until your heels rest against the wall.',
      'Keep your body straight and core braced.',
      'Hold, breathing steadily, then come down with control.',
    ],
    commonMistakes: ['Overarching the lower back', 'Attempting without a spotter/clear space the first few times'],
    musclesWorked: ['Deltoids', 'Triceps', 'Core'],
  ),
  Exercise(
    name: 'Pike Walk-Ups',
    bodyPart: 'shoulders',
    level: 'advanced',
    duration: '10 reps',
    rest: '15 sec',
    goal: 'build_muscle',
    instructions: [
      'Start in a pike position (hips high, hands and feet on the floor).',
      'Lower into a pike push-up, then push back up.',
      'Walk your hands forward slightly into a high plank, then back to pike.',
      'Repeat, keeping the motion controlled throughout.',
    ],
    commonMistakes: ['Rushing the hand-walk transitions', 'Losing the pike hip position'],
    musclesWorked: ['Deltoids', 'Triceps', 'Core'],
  ),
];

// ---------------------------------------------------------------------------
// FULL BODY (includes mobility/stretch work for recovery + the
// "Flexibility & Stretch" challenge package)
// ---------------------------------------------------------------------------
const _fullBody = <Exercise>[
  Exercise(
    name: 'Standing Hamstring Stretch',
    bodyPart: 'full_body',
    level: 'beginner',
    duration: '30 sec each side',
    goal: 'keep_fit',
    instructions: [
      'Stand tall and extend one leg forward, heel on the floor, toes up.',
      'Hinge at the hips, keeping your back flat, until you feel a stretch.',
      'Hold, breathing steadily.',
      'Switch legs and repeat.',
    ],
    commonMistakes: ['Rounding the back to reach further', 'Bouncing instead of holding still'],
    musclesWorked: ['Hamstrings', 'Lower back'],
  ),
  Exercise(
    name: 'Cat-Cow Stretch',
    bodyPart: 'full_body',
    level: 'beginner',
    duration: '30 sec',
    goal: 'keep_fit',
    instructions: [
      'Start on hands and knees, wrists under shoulders, knees under hips.',
      'Inhale, drop your belly, lift your chest and tailbone (Cow).',
      'Exhale, round your spine, tuck your chin and tailbone (Cat).',
      'Flow slowly between the two positions with your breath.',
    ],
    commonMistakes: ['Moving too fast to sync with breathing', 'Only moving the neck instead of the whole spine'],
    musclesWorked: ['Spinal mobility', 'Core'],
  ),
  Exercise(
    name: "Child's Pose Stretch",
    bodyPart: 'full_body',
    level: 'beginner',
    duration: '30 sec',
    goal: 'keep_fit',
    instructions: [
      'Kneel on the floor, big toes touching, knees wide.',
      'Sit your hips back toward your heels.',
      'Reach your arms forward and lower your chest toward the floor.',
      'Relax and breathe deeply, holding the stretch.',
    ],
    commonMistakes: ['Forcing the hips down too fast', 'Holding tension in the shoulders'],
    musclesWorked: ['Lower back', 'Hips', 'Shoulders'],
  ),
  Exercise(
    name: 'Hip Flexor Stretch',
    bodyPart: 'full_body',
    level: 'beginner',
    duration: '30 sec each side',
    goal: 'keep_fit',
    instructions: [
      'Kneel on one knee with the other foot planted in front, knee bent 90°.',
      'Shift your weight forward gently until you feel a stretch in the back hip.',
      'Keep your torso upright, don\'t lean forward.',
      'Hold, then switch sides.',
    ],
    commonMistakes: ['Leaning the torso forward instead of shifting the hips', 'Letting the front knee travel past the toes'],
    musclesWorked: ['Hip flexors', 'Quadriceps'],
  ),
  Exercise(
    name: 'Squat to Overhead Reach',
    bodyPart: 'full_body',
    level: 'intermediate',
    duration: '15 reps',
    goal: 'build_muscle',
    instructions: [
      'Stand with feet shoulder-width apart, arms by your sides.',
      'Lower into a squat, letting your arms swing down between your knees.',
      'Drive up out of the squat, reaching both arms overhead.',
      'Return to the start and repeat.',
    ],
    commonMistakes: ['Rounding the lower back during the squat', 'Reaching the arms up before the legs are extended'],
    musclesWorked: ['Quadriceps', 'Glutes', 'Shoulders', 'Core'],
  ),
  Exercise(
    name: 'Bodyweight Burpees (Full Body)',
    bodyPart: 'full_body',
    level: 'advanced',
    duration: '30 sec',
    rest: '20 sec',
    goal: 'burn_fat',
    lowImpact: false,
    maxAge: 45,
    instructions: [
      'Start standing, then squat down and place your hands on the floor.',
      'Kick your feet back into a plank position.',
      'Perform a push-up, then jump your feet back to your hands.',
      'Explosively jump up, reaching your arms overhead.',
    ],
    commonMistakes: ['Skipping the push-up depth', 'Landing the jump stiff-legged'],
    musclesWorked: ['Full body — chest, legs, core, shoulders'],
  ),
  Exercise(
    name: 'Bear Crawl',
    bodyPart: 'full_body',
    level: 'advanced',
    duration: '30 sec',
    rest: '20 sec',
    goal: 'build_muscle',
    instructions: [
      'Start on hands and knees, then lift your knees an inch off the floor.',
      'Crawl forward by moving opposite hand and foot together.',
      'Keep your back flat and hips low throughout.',
      'Crawl forward and backward for the duration.',
    ],
    commonMistakes: ['Letting the hips pike up too high', 'Moving the same-side hand and foot together'],
    musclesWorked: ['Core', 'Shoulders', 'Quadriceps'],
  ),
  Exercise(
    name: 'Full-Body Stretch Flow',
    bodyPart: 'full_body',
    level: 'beginner',
    duration: '30 sec',
    goal: 'keep_fit',
    instructions: [
      'Stand tall, then hinge forward into a standing forward fold.',
      'Let your head and arms hang heavy, knees soft.',
      'Slowly roll up to standing, then arch gently into a standing backbend (Cobra-like reach).',
      'Repeat the flow slowly, breathing throughout.',
    ],
    commonMistakes: ['Bouncing in the forward fold', 'Overarching the lower back on the backbend'],
    musclesWorked: ['Hamstrings', 'Spine', 'Shoulders'],
  ),
];

// ---------------------------------------------------------------------------
// CARDIO (jump-based HIIT moves, each paired with a low-impact alternative)
// ---------------------------------------------------------------------------
const _cardio = <Exercise>[
  Exercise(
    name: 'Jumping Jacks',
    bodyPart: 'cardio',
    level: 'beginner',
    duration: '30 sec',
    goal: 'burn_fat',
    lowImpact: false,
    maxAge: 55,
    instructions: [
      'Stand with feet together, arms by your sides.',
      'Jump your feet out wide while raising your arms overhead.',
      'Jump back to the start position.',
      'Repeat at a steady, sustainable pace.',
    ],
    commonMistakes: ['Landing flat-footed instead of on the balls of the feet', 'Losing rhythm/pace too quickly'],
    musclesWorked: ['Full body — cardio conditioning, calves, shoulders'],
  ),
  Exercise(
    name: 'Marching in Place',
    bodyPart: 'cardio',
    level: 'beginner',
    duration: '30 sec',
    goal: 'burn_fat',
    instructions: [
      // Low-impact alternative to Jumping Jacks — no ceiling on maxAge.
      'Stand tall and march in place, lifting your knees to hip height.',
      'Pump your arms naturally as you march.',
      'Keep a steady, brisk pace.',
      'Land softly on the balls of your feet each step.',
    ],
    commonMistakes: ['Barely lifting the knees', 'Slouching the posture while marching'],
    musclesWorked: ['Hip flexors', 'Cardio conditioning'],
  ),
  Exercise(
    name: 'High Knees',
    bodyPart: 'cardio',
    level: 'intermediate',
    duration: '30 sec',
    goal: 'burn_fat',
    lowImpact: false,
    maxAge: 50,
    instructions: [
      'Stand tall, then jog in place, driving your knees up to hip height.',
      'Pump your arms in rhythm with your legs.',
      'Stay on the balls of your feet.',
      'Keep the pace quick but controlled.',
    ],
    commonMistakes: ['Leaning back instead of staying upright', 'Knees not reaching hip height'],
    musclesWorked: ['Hip flexors', 'Quadriceps', 'Cardio conditioning'],
  ),
  Exercise(
    name: 'Standing Toe Taps',
    bodyPart: 'cardio',
    level: 'beginner',
    duration: '30 sec',
    goal: 'burn_fat',
    instructions: [
      // Low-impact alternative to High Knees.
      'Stand tall next to a low step or an imaginary line on the floor.',
      'Alternate tapping each foot forward onto the step/line.',
      'Keep the movement light and controlled.',
      'Pump your arms gently for rhythm.',
    ],
    commonMistakes: ['Tapping too hard/heavily instead of lightly', 'Losing balance from rushing'],
    musclesWorked: ['Hip flexors', 'Cardio conditioning'],
  ),
  Exercise(
    name: 'Butt Kicks',
    bodyPart: 'cardio',
    level: 'intermediate',
    duration: '30 sec',
    goal: 'burn_fat',
    lowImpact: false,
    maxAge: 50,
    instructions: [
      'Jog in place, kicking your heels back to touch your glutes.',
      'Keep your knees pointing down, not forward.',
      'Pump your arms in rhythm.',
      'Keep the pace quick and light on your feet.',
    ],
    commonMistakes: ['Knees drifting forward instead of down', 'Leaning the torso too far forward'],
    musclesWorked: ['Hamstrings', 'Cardio conditioning'],
  ),
  Exercise(
    name: 'Step Touch',
    bodyPart: 'cardio',
    level: 'beginner',
    duration: '30 sec',
    goal: 'burn_fat',
    instructions: [
      // Low-impact alternative to Butt Kicks.
      'Step your right foot out to the side, then tap your left foot beside it.',
      'Step your left foot back out to the side, tap the right foot beside it.',
      'Add a light arm swing for rhythm.',
      'Keep your knees soft throughout.',
    ],
    commonMistakes: ['Stepping too small to feel like exercise', 'Locking the knees straight'],
    musclesWorked: ['Calves', 'Cardio conditioning'],
  ),
  Exercise(
    name: 'Burpees',
    bodyPart: 'cardio',
    level: 'advanced',
    duration: '30 sec',
    rest: '20 sec',
    goal: 'burn_fat',
    lowImpact: false,
    maxAge: 45,
    instructions: [
      'Start standing, squat down and place hands on the floor.',
      'Jump feet back into a plank, then perform a push-up.',
      'Jump feet back up to your hands.',
      'Explosively jump up with arms overhead, then repeat.',
    ],
    commonMistakes: ['Rushing form to go faster', 'Landing the final jump stiff-legged'],
    musclesWorked: ['Full body — cardio + strength'],
  ),
  Exercise(
    name: 'Squat Jumps',
    bodyPart: 'cardio',
    level: 'advanced',
    duration: '15 reps',
    rest: '20 sec',
    goal: 'burn_fat',
    lowImpact: false,
    maxAge: 45,
    instructions: [
      'Start in a squat position, feet shoulder-width apart.',
      'Lower into a squat, then jump explosively upward.',
      'Land softly, absorbing impact through bent knees, straight back into a squat.',
      'Repeat continuously for the duration.',
    ],
    commonMistakes: ['Landing with locked knees', 'Knees caving in on landing'],
    musclesWorked: ['Quadriceps', 'Glutes', 'Calves'],
  ),
];

/// All 64 exercises across the 8 body parts — 8 per body part, a mix of
/// beginner/intermediate/advanced levels, per the task's minimum-60 /
/// full-coverage requirement (verified in test/exercise_data_test.dart).
final List<Exercise> allExercises = [
  ..._abs,
  ..._arms,
  ..._chest,
  ..._back,
  ..._legs,
  ..._shoulders,
  ..._fullBody,
  ..._cardio,
];

List<Exercise> exercisesForBodyPart(String bodyPart) =>
    allExercises.where((e) => e.bodyPart == bodyPart).toList();

List<Exercise> exercisesForBodyPartAndLevel(String bodyPart, String level) =>
    allExercises.where((e) => e.bodyPart == bodyPart && e.level == level).toList();

List<Exercise> exercisesForGoal(String goal) =>
    allExercises.where((e) => e.goal == goal || e.goal == 'all').toList();

// ---------------------------------------------------------------------------
// CHALLENGE PACKAGES — each has a pool of relevant exercises; the 30-day
// plan cycles through that pool with 4 exercises/day and a rest day every
// 7th day (ACSM: programmed recovery days support adaptation and reduce
// overtraining/injury risk in a 30-day continuous program).
// ---------------------------------------------------------------------------
class ChallengePackage {
  ChallengePackage({
    required this.id,
    required this.name,
    required this.tagline,
    required this.icon,
    required this.color,
    required this.pool,
    this.durationDays = 30,
    this.exercisesPerDay = 4,
  }) : dayPlans = _generatePlan(pool, durationDays, exercisesPerDay);

  final String id;
  final String name;
  final String tagline;
  final IconData icon;
  final Color color;
  final List<Exercise> pool;
  final int durationDays;
  final int exercisesPerDay;

  /// Index 0 = Day 1. An empty list means a scheduled rest day.
  final List<List<Exercise>> dayPlans;

  static List<List<Exercise>> _generatePlan(List<Exercise> pool, int days, int perDay) {
    if (pool.isEmpty) return List.generate(days, (_) => const []);
    return List.generate(days, (i) {
      final day = i + 1;
      if (day % 7 == 0) return const []; // scheduled rest day
      return List.generate(perDay, (j) => pool[(i * perDay + j) % pool.length]);
    });
  }
}

List<Exercise> _poolForBodyParts(List<String> parts) =>
    allExercises.where((e) => parts.contains(e.bodyPart)).toList();

final List<ChallengePackage> challengePackages = [
  ChallengePackage(
    id: 'full_body_blast',
    name: 'Full Body Blast',
    tagline: '30-day full body challenge',
    icon: Icons.whatshot_rounded,
    color: const Color(0xFFEF4444),
    pool: _poolForBodyParts(['full_body', 'legs', 'chest', 'back']),
  ),
  ChallengePackage(
    id: 'core_crusher',
    name: 'Core Crusher',
    tagline: '30-day abs & core focus',
    icon: Icons.grid_view_rounded,
    color: const Color(0xFF8B5CF6),
    pool: _poolForBodyParts(['abs']),
  ),
  ChallengePackage(
    id: 'upper_body_power',
    name: 'Upper Body Power',
    tagline: 'Arms, chest, shoulders',
    icon: Icons.fitness_center_rounded,
    color: const Color(0xFF3B82F6),
    pool: _poolForBodyParts(['arms', 'chest', 'shoulders']),
  ),
  ChallengePackage(
    id: 'fat_burner_hiit',
    name: 'Fat Burner HIIT',
    tagline: 'High-intensity cardio mix',
    icon: Icons.local_fire_department_rounded,
    color: const Color(0xFFF97316),
    pool: exercisesForGoal('burn_fat'),
  ),
  ChallengePackage(
    id: 'flexibility_stretch',
    name: 'Flexibility & Stretch',
    tagline: 'Mobility and recovery',
    icon: Icons.self_improvement_rounded,
    color: const Color(0xFF14B8A6),
    pool: allExercises.where((e) => e.bodyPart == 'full_body' && e.lowImpact).toList(),
  ),
  ChallengePackage(
    id: 'beginner_kickstart',
    name: 'Beginner Kickstart',
    tagline: '30-day starter plan',
    icon: Icons.emoji_events_rounded,
    color: const Color(0xFF12805C),
    pool: allExercises.where((e) => e.level == 'beginner').toList(),
  ),
];
