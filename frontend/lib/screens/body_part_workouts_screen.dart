import 'package:flutter/material.dart';

import '../data/exercise_data.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/exercise_list_tile.dart';
import 'exercise_detail_screen.dart';

/// Section 3's "Train by Body Part" detail screen — [Beginner]
/// [Intermediate] [Advanced] tabs, each listing that body part's exercises
/// at that level.
class BodyPartWorkoutsScreen extends StatelessWidget {
  const BodyPartWorkoutsScreen({super.key, required this.bodyPart});

  final String bodyPart;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: kLevels.length,
      child: Scaffold(
        backgroundColor: AppColors.scaffoldBg(context),
        appBar: AppBar(
          backgroundColor: AppColors.scaffoldBg(context),
          elevation: 0,
          foregroundColor: AppColors.textPrimaryOf(context),
          title: Text(bodyPartLabels[bodyPart] ?? bodyPart, style: AppTextStyles.headingOf(context).copyWith(fontSize: 20)),
          bottom: TabBar(
            labelColor: AppColors.accentOf(context),
            unselectedLabelColor: AppColors.textMutedOf(context),
            indicatorColor: AppColors.accentOf(context),
            tabs: kLevels.map((l) => Tab(text: levelLabels[l])).toList(),
          ),
        ),
        body: TabBarView(
          children: kLevels.map((level) => _ExerciseLevelList(bodyPart: bodyPart, level: level)).toList(),
        ),
      ),
    );
  }
}

class _ExerciseLevelList extends StatelessWidget {
  const _ExerciseLevelList({required this.bodyPart, required this.level});

  final String bodyPart;
  final String level;

  @override
  Widget build(BuildContext context) {
    final exercises = exercisesForBodyPartAndLevel(bodyPart, level);
    if (exercises.isEmpty) {
      return Center(
        child: Text(
          'No ${levelLabels[level]?.toLowerCase()} exercises for this body part yet.',
          style: TextStyle(color: AppColors.textMutedOf(context)),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: exercises.length,
      itemBuilder: (context, index) {
        final exercise = exercises[index];
        return ExerciseListTile(
          exercise: exercise,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ExerciseDetailScreen(exercise: exercise, queue: [exercise], level: level),
            ),
          ),
        );
      },
    );
  }
}
