import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/exercise_data.dart';
import '../providers/exercise_provider.dart';
import '../providers/profile_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/exercise_personalization.dart';
import '../widgets/exercise_list_tile.dart';
import 'exercise_detail_screen.dart';
import '../widgets/exercise_save_feedback.dart';

const _durationOptions = [10, 20, 30, 45];

/// Section 6 — "Build Your Own Plan": body-part multi-select, difficulty,
/// duration, gender/age auto-filled (read-only) from the profile, then a
/// generated exercise list that can be saved (and re-accessed via the
/// "Your Saved Plans" list further down this same screen) or started
/// immediately.
class CustomPlanBuilderScreen extends StatefulWidget {
  const CustomPlanBuilderScreen({super.key});

  @override
  State<CustomPlanBuilderScreen> createState() => _CustomPlanBuilderScreenState();
}

class _CustomPlanBuilderScreenState extends State<CustomPlanBuilderScreen> {
  final Set<String> _selectedBodyParts = {};
  String _level = 'beginner';
  int _durationMinutes = 20;
  List<Exercise>? _generated;

  /// How many exercises fit in [_durationMinutes] at [_level]'s work/rest
  /// timing across the session's 3 sets-per-exercise — a rough but
  /// reasonable duration estimate, not a hard guarantee.
  int _exerciseCountForDuration() {
    final timing = workoutTimingForLevel(_level);
    const setsPerExercise = 3;
    final perExerciseSeconds =
        timing.workSeconds * setsPerExercise + timing.restSeconds * setsPerExercise;
    final totalSeconds = _durationMinutes * 60;
    final count = (totalSeconds / perExerciseSeconds).round();
    return count.clamp(3, 12);
  }

  void _generatePlan(int age) {
    if (_selectedBodyParts.isEmpty) return;
    final count = _exerciseCountForDuration();

    var candidates = allExercises
        .where((e) => _selectedBodyParts.contains(e.bodyPart) && e.level == _level && e.suitableForAge(age))
        .toList();
    if (candidates.length < count) {
      candidates = allExercises
          .where((e) => _selectedBodyParts.contains(e.bodyPart) && e.suitableForAge(age))
          .toList();
    }
    candidates.sort((a, b) => a.name.compareTo(b.name));

    setState(() => _generated = candidates.take(count).toList());
  }

  Future<void> _deletePlan(BuildContext context, CustomPlan plan) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Plan'),
        content: Text('Delete "${plan.title}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await saveOrWarn(context, context.read<ExerciseProvider>().deleteCustomPlan(plan.id));
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider>().profile;
    final exerciseProvider = context.watch<ExerciseProvider>();

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: AppColors.scaffoldBg(context),
        elevation: 0,
        foregroundColor: AppColors.textPrimaryOf(context),
        title: Text('Build Your Own Plan', style: AppTextStyles.headingOf(context).copyWith(fontSize: 20)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          _Label('BODY PARTS'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: kBodyParts
                .map(
                  (bp) => FilterChip(
                    label: Text(bodyPartLabels[bp] ?? bp),
                    selected: _selectedBodyParts.contains(bp),
                    onSelected: (selected) => setState(() {
                      if (selected) {
                        _selectedBodyParts.add(bp);
                      } else {
                        _selectedBodyParts.remove(bp);
                      }
                    }),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 20),
          _Label('DIFFICULTY'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: kLevels
                .map(
                  (level) => ChoiceChip(
                    label: Text(levelLabels[level]!),
                    selected: _level == level,
                    onSelected: (_) => setState(() => _level = level),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 20),
          _Label('DURATION'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: _durationOptions
                .map(
                  (min) => ChoiceChip(
                    label: Text('$min min'),
                    selected: _durationMinutes == min,
                    onSelected: (_) => setState(() => _durationMinutes = min),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 20),
          _Label('YOUR PROFILE (from your health stats)'),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _ReadOnlyField(label: 'Gender', value: profile.gender)),
              const SizedBox(width: 12),
              Expanded(child: _ReadOnlyField(label: 'Age', value: '${profile.age}')),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _selectedBodyParts.isEmpty ? null : () => _generatePlan(profile.age),
              child: const Text('Generate Plan'),
            ),
          ),
          if (_generated != null) ...[
            const SizedBox(height: 20),
            _Label('GENERATED PLAN (${_generated!.length} exercises)'),
            const SizedBox(height: 10),
            ..._generated!.map(
              (exercise) => ExerciseListTile(
                exercise: exercise,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ExerciseDetailScreen(
                      exercise: exercise,
                      queue: _generated!,
                      level: _level,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final saved = await saveOrWarn(context, exerciseProvider.saveCustomPlan(
                        CustomPlan(
                          id: DateTime.now().microsecondsSinceEpoch.toString(),
                          title:
                              '$_durationMinutes min ${levelLabels[_level]} · ${_selectedBodyParts.map((b) => bodyPartLabels[b]).join('/')}',
                          bodyParts: _selectedBodyParts.toList(),
                          level: _level,
                          durationMinutes: _durationMinutes,
                          exercises: _generated!,
                          createdAt: DateTime.now(),
                        ),
                      ));
                      if (saved) {
                        messenger.showSnackBar(const SnackBar(content: Text('Plan saved')));
                      }
                    },
                    child: const Text('Save Plan'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ExerciseDetailScreen(
                          exercise: _generated!.first,
                          queue: _generated!,
                          level: _level,
                        ),
                      ),
                    ),
                    child: const Text('Start Plan'),
                  ),
                ),
              ],
            ),
          ],
          if (exerciseProvider.customPlans.isNotEmpty) ...[
            const SizedBox(height: 28),
            _Label('YOUR SAVED PLANS'),
            const SizedBox(height: 10),
            ...exerciseProvider.customPlans.reversed.map(
              (plan) => InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ExerciseDetailScreen(
                      exercise: plan.exercises.first,
                      queue: plan.exercises,
                      level: plan.level,
                    ),
                  ),
                ),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.cardOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.borderOf(context)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.bookmark_rounded, color: AppColors.accentOf(context)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          plan.title,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimaryOf(context),
                          ),
                        ),
                      ),
                      IconButton(
                        key: Key('delete-plan-${plan.id}'),
                        tooltip: 'Delete plan',
                        icon: Icon(Icons.delete_outline_rounded, color: AppColors.textMutedOf(context)),
                        onPressed: () => _deletePlan(context, plan),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.5,
        color: AppColors.textMutedOf(context),
      ),
    );
  }
}

class _ReadOnlyField extends StatelessWidget {
  const _ReadOnlyField({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: AppColors.textMutedOf(context))),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimaryOf(context),
            ),
          ),
        ],
      ),
    );
  }
}
