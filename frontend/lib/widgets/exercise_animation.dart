import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/exercise_motion.dart';
import '../providers/profile_provider.dart';

/// The figure for the signed-in user (male or female, from the profile).
/// Falls back to the female figure where there is no profile to read.
MotionFigure motionFigureOf(BuildContext context) {
  try {
    return figureForGender(Provider.of<ProfileProvider>(context).profile.gender);
  } on ProviderNotFoundException {
    return MotionFigure.female;
  }
}

/// A looping animated demonstration of an exercise. The animation plays by
/// itself; when the phone asks for no animations a still picture of the start
/// position is shown instead.
class ExerciseAnimation extends StatelessWidget {
  const ExerciseAnimation({
    super.key,
    required this.slug,
    required this.figure,
    this.view = MotionView.side,
    this.size = 220,
  });

  final String slug;
  final MotionFigure figure;
  final MotionView view;
  final double size;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final path = still ? motionPosterAsset(slug, figure) : motionAsset(slug, figure, view);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Image.asset(
        path,
        // A new picture for a new exercise, figure or view (no old one left playing).
        key: ValueKey(path),
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        excludeFromSemantics: true,
      ),
    );
  }
}

/// The start position, small, for lists.
class ExerciseThumbnail extends StatelessWidget {
  const ExerciseThumbnail({super.key, required this.slug, required this.figure, this.size = 44});

  final String slug;
  final MotionFigure figure;
  final double size;

  @override
  Widget build(BuildContext context) => ClipOval(
    child: Image.asset(
      motionPosterAsset(slug, figure),
      width: size,
      height: size,
      fit: BoxFit.cover,
      alignment: Alignment.topCenter,
      cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
      excludeFromSemantics: true,
    ),
  );
}
