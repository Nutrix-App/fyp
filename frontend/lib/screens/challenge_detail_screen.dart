import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/exercise_data.dart';
import '../providers/exercise_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'exercise_detail_screen.dart';
import '../widgets/exercise_save_feedback.dart';

/// Section 1's package-detail screen — the 30-day day-by-day plan, a "Start
/// Challenge" action, and progress ("Day N/30 complete").
class ChallengeDetailScreen extends StatelessWidget {
  const ChallengeDetailScreen({super.key, required this.package});

  final ChallengePackage package;

  @override
  Widget build(BuildContext context) {
    final exerciseProvider = context.watch<ExerciseProvider>();
    final started = exerciseProvider.isStarted(package.id);
    final currentDay = exerciseProvider.currentDayFor(package.id, package.durationDays);

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: AppColors.scaffoldBg(context),
        elevation: 0,
        foregroundColor: AppColors.textPrimaryOf(context),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: package.color, shape: BoxShape.circle),
                        child: Icon(package.icon, color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(package.name, style: AppTextStyles.headingOf(context).copyWith(fontSize: 22)),
                            Text(package.tagline, style: AppTextStyles.bodyOf(context)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (started)
                    Text(
                      'Day $currentDay/${package.durationDays} — keep it up!',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: package.color,
                      ),
                    )
                  else
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => saveOrWarn(context, exerciseProvider.startChallenge(package.id)),
                        child: const Text('Start Challenge'),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                itemCount: package.durationDays,
                itemBuilder: (context, index) {
                  final day = index + 1;
                  final dayExercises = package.dayPlans[index];
                  final isRestDay = dayExercises.isEmpty;
                  final isDone = exerciseProvider.isDayCompleted(package.id, day);
                  final isUnlocked = started && day <= currentDay;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.cardOf(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDone ? package.color : AppColors.borderOf(context),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isDone
                              ? Icons.check_circle_rounded
                              : (isRestDay ? Icons.bedtime_rounded : Icons.circle_outlined),
                          color: isDone ? package.color : AppColors.textMutedOf(context),
                          size: 20,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Day $day',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimaryOf(context),
                                ),
                              ),
                              Text(
                                isRestDay
                                    ? 'Rest Day'
                                    : '${dayExercises.length} exercises — ${dayExercises.map((e) => e.name).join(', ')}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
                              ),
                            ],
                          ),
                        ),
                        if (!isRestDay && isUnlocked)
                          TextButton(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ExerciseDetailScreen(
                                  exercise: dayExercises.first,
                                  queue: dayExercises,
                                  level: dayExercises.first.level,
                                  // Only a finished workout marks the day done.
                                  onComplete: () {
                                    if (context.mounted) {
                                      saveOrWarn(context, exerciseProvider.completeDay(package.id, day));
                                    }
                                  },
                                ),
                              ),
                            ),
                            child: Text(isDone ? 'Redo' : 'Go'),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
