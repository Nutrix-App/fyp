import 'package:flutter/material.dart';

import '../data/exercise_data.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/exercise_list_tile.dart';
import 'exercise_detail_screen.dart';

/// Section 5's "Train by Goal" detail screen — a curated exercise list for
/// the selected goal (burn_fat/build_muscle/keep_fit), 5-6 items with a
/// duration + difficulty badge each.
class GoalWorkoutsScreen extends StatelessWidget {
  const GoalWorkoutsScreen({super.key, required this.goal});

  final String goal;

  @override
  Widget build(BuildContext context) {
    final exercises = exercisesForGoal(goal).take(6).toList();

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: AppColors.scaffoldBg(context),
        elevation: 0,
        foregroundColor: AppColors.textPrimaryOf(context),
        title: Text(
          '${goalEmoji[goal] ?? ''} ${goalLabels[goal]}',
          style: AppTextStyles.headingOf(context).copyWith(fontSize: 20),
        ),
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(20),
        itemCount: exercises.length,
        itemBuilder: (context, index) {
          final exercise = exercises[index];
          return ExerciseListTile(
            exercise: exercise,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ExerciseDetailScreen(
                  exercise: exercise,
                  queue: [exercise],
                  level: exercise.level,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
