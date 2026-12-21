import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/exercise_provider.dart';
import '../theme/app_colors.dart';
import '../utils/pkt_date.dart';

/// Every finished workout, newest first.
class WorkoutHistoryScreen extends StatelessWidget {
  const WorkoutHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final workouts = context.watch<ExerciseProvider>().workouts.reversed.toList();
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: AppColors.scaffoldBg(context),
        elevation: 0,
        foregroundColor: AppColors.textPrimaryOf(context),
        title: const Text('Workout History'),
      ),
      body: SafeArea(
        child: workouts.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    'No workouts yet. Finish a set and it will show here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textSecondaryOf(context)),
                  ),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                itemCount: workouts.length,
                itemBuilder: (context, i) {
                  final w = workouts[i];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.cardOf(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.borderOf(context)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          w.planDay == null
                              ? Icons.sports_gymnastics_rounded
                              : (w.complete ? Icons.check_circle_rounded : Icons.timelapse_rounded),
                          color: AppColors.accentOf(context),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                w.planDay == null ? 'Practice · ${w.title}' : w.title,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimaryOf(context),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${pktFullDateLabel(pktDayKey(w.completedAt))} · '
                                '${w.exerciseCount} exercise${w.exerciseCount == 1 ? '' : 's'}'
                                '${w.setsDone > 0 ? ', ${w.setsDone} sets' : ''} · '
                                '${w.minutes} min · ≈ ${w.kcal} kcal'
                                '${w.complete ? '' : ' · not finished'}',
                                style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}
