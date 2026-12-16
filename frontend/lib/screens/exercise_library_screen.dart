import 'package:flutter/material.dart';

import '../data/exercise_data.dart';
import '../theme/app_colors.dart';
import '../widgets/exercise_list_tile.dart';
import '../widgets/workout_actions.dart';
import 'exercise_detail_screen.dart';

/// Every exercise, filtered by body part and goal — to look up how to do
/// one or to practise it. The plan itself is on the Exercise tab.
class ExerciseLibraryScreen extends StatefulWidget {
  const ExerciseLibraryScreen({super.key});

  @override
  State<ExerciseLibraryScreen> createState() => _ExerciseLibraryScreenState();
}

class _ExerciseLibraryScreenState extends State<ExerciseLibraryScreen> {
  String? _bodyPart; // null = all
  String? _goal; // null = all

  List<Exercise> get _matches => [
    for (final e in (_goal == null ? allExercises : exercisesForGoal(_goal!)))
      if (_bodyPart == null || e.bodyPart == _bodyPart) e,
  ];

  void _open(Exercise exercise) {
    final actions = WorkoutActions.of(context, title: exercise.name, exerciseCount: 1, level: exercise.level);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ExerciseDetailScreen(
          exercise: exercise,
          queue: [exercise],
          level: exercise.level,
          onComplete: actions.onComplete,
        ),
      ),
    );
  }

  Widget _chips(String keyPrefix, Map<String, String> options, String? selected, ValueChanged<String?> onSelect) {
    return SingleChildScrollView(
      key: Key('$keyPrefix-chips'),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          for (final entry in {'': 'All', ...options}.entries) ...[
            ChoiceChip(
              key: Key('$keyPrefix-${entry.key.isEmpty ? 'all' : entry.key}'),
              label: Text(entry.value),
              selected: selected == (entry.key.isEmpty ? null : entry.key),
              onSelected: (_) => onSelect(entry.key.isEmpty ? null : entry.key),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final matches = _matches;
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: AppColors.scaffoldBg(context),
        elevation: 0,
        foregroundColor: AppColors.textPrimaryOf(context),
        title: const Text('Exercise Library'),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _chips('part', bodyPartLabels, _bodyPart, (v) => setState(() => _bodyPart = v)),
            const SizedBox(height: 4),
            _chips(
              'goal',
              {for (final e in goalLabels.entries) if (e.key != 'all') e.key: e.value},
              _goal,
              (v) => setState(() => _goal = v),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
              child: Text(
                '${matches.length} exercise${matches.length == 1 ? '' : 's'}',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
              ),
            ),
            Expanded(
              child: matches.isEmpty
                  ? Center(
                      child: Text(
                        'No exercises match both filters.',
                        style: TextStyle(color: AppColors.textSecondaryOf(context)),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                      itemCount: matches.length,
                      itemBuilder: (context, i) =>
                          ExerciseListTile(exercise: matches[i], onTap: () => _open(matches[i])),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
