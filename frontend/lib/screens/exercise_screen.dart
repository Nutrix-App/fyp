import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/exercise_data.dart';
import '../navigation/route_names.dart';
import '../providers/exercise_provider.dart';
import '../providers/profile_provider.dart';
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/exercise_personalization.dart';
import '../utils/monthly_plan.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/body_part_card.dart';
import '../widgets/challenge_package_card.dart';
import '../widgets/exercise_list_tile.dart';
import '../widgets/goal_card.dart';
import '../widgets/initials_avatar.dart';
import '../widgets/log_choice_sheet.dart';
import 'challenge_detail_screen.dart';
import 'custom_plan_builder_screen.dart';
import 'exercise_detail_screen.dart';
import 'body_part_workouts_screen.dart';
import 'goal_workouts_screen.dart';
import 'monthly_plan_screen.dart';
import 'history_screen.dart';
import 'profile_screen.dart';

/// The Exercise tab's hub — a "Home Workout, No Equipment"-style home
/// screen: challenge packages, a personalized plan (from the user's own
/// profile — gender/age/goal, read from [ProfileProvider], never
/// hardcoded), body-part browsing, goal-based curated workouts, and the
/// custom-plan builder. All exercise data is local/hardcoded (see
/// lib/data/exercise_data.dart) — no backend calls.
class ExerciseScreen extends StatelessWidget {
  const ExerciseScreen({super.key, this.mealService, this.tokenStorage});

  /// Forwarded to History/Profile (which eager-fetch on open) so the DI
  /// chain stays intact — not used by this screen itself.
  final MealService? mealService;
  final TokenStorage? tokenStorage;

  void _push(BuildContext context, Widget screen, {String? name}) {
    Navigator.of(context).push(
      PageRouteBuilder(
        settings: name != null ? RouteSettings(name: name) : null,
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, animation, __) => screen,
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider>().profile;
    final exerciseProvider = context.watch<ExerciseProvider>();

    final todayLevel = intensityLevelForAge(profile.age);
    final todayTiming = workoutTimingForLevel(todayLevel);
    final todayPlan = personalizedPlanToday(
      pool: allExercises,
      gender: profile.gender,
      age: profile.age,
      goal: profile.goal,
    );

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: const LogChoiceFab(),
      bottomNavigationBar: AppBottomNav(
        current: AppTab.exercise,
        onHomeTap: () => Navigator.of(context).popUntil((route) => route.isFirst),
        onHistoryTap: () => _push(
          context,
          HistoryScreen(mealService: mealService, tokenStorage: tokenStorage),
        ),
        onExerciseTap: () {},
        onProfileTap: () => _push(
          context,
          ProfileScreen(mealService: mealService, tokenStorage: tokenStorage),
          name: profileRouteName,
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Flexible(
                  child: Text('Exercise', style: AppTextStyles.logo, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => _push(
                    context,
                    ProfileScreen(mealService: mealService, tokenStorage: tokenStorage),
                    name: profileRouteName,
                  ),
                  customBorder: const CircleBorder(),
                  child: InitialsAvatar(
                    name: profile.name,
                    photoBytes: context.watch<ProfileProvider>().photoBytes,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // --- Monthly Plan (auto-suggested level) -------------------
            _MonthlyPlanCard(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const MonthlyPlanScreen()),
              ),
            ),
            const SizedBox(height: 28),

            // --- Section 1: Challenge Packages -------------------------
            _SectionHeading('Challenge Packages'),
            const SizedBox(height: 12),
            SizedBox(
              height: 192,
              child: ListView.separated(
                key: const Key('challengePackagesList'),
                scrollDirection: Axis.horizontal,
                itemCount: challengePackages.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final package = challengePackages[index];
                  final started = exerciseProvider.isStarted(package.id);
                  return ChallengePackageCard(
                    package: package,
                    currentDay: started
                        ? exerciseProvider.currentDayFor(package.id, package.durationDays)
                        : null,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => ChallengeDetailScreen(package: package)),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 28),

            // --- Section 2: Personalized Plan ---------------------------
            _SectionHeading('Your Plan Today'),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.cardOf(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.borderOf(context)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${levelLabels[todayLevel]} · ${todayTiming.workSeconds}s work / ${todayTiming.restSeconds}s rest',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.accentOf(context),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (todayPlan.isEmpty)
                    Text(
                      'Complete your profile to get a personalized plan.',
                      style: AppTextStyles.body,
                    )
                  else ...[
                    ...todayPlan.map(
                      (exercise) => ExerciseListTile(
                        exercise: exercise,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ExerciseDetailScreen(
                              exercise: exercise,
                              queue: todayPlan,
                              level: todayLevel,
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ExerciseDetailScreen(
                              exercise: todayPlan.first,
                              queue: todayPlan,
                              level: todayLevel,
                            ),
                          ),
                        ),
                        child: const Text('Start Today\'s Plan'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 28),

            // --- Section 3: Body Focus -----------------------------------
            _SectionHeading('Train by Body Part'),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.5,
              children: kBodyParts
                  .map(
                    (bodyPart) => BodyPartCard(
                      bodyPart: bodyPart,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => BodyPartWorkoutsScreen(bodyPart: bodyPart),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 28),

            // --- Section 5: Goal-Based ------------------------------------
            _SectionHeading('Train by Goal'),
            const SizedBox(height: 12),
            SizedBox(
              height: 118,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: 3,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final goal = ['burn_fat', 'build_muscle', 'keep_fit'][index];
                  return GoalCard(
                    goal: goal,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => GoalWorkoutsScreen(goal: goal)),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 28),

            // --- Section 6: Custom Plan Builder ---------------------------
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const CustomPlanBuilderScreen()),
                ),
                icon: const Icon(Icons.build_rounded),
                label: const Text('Build Your Own Plan'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w800,
        color: AppColors.textPrimaryOf(context),
      ),
    );
  }
}

/// Entry card for the 30-day monthly plan — shows the suggested/chosen
/// level and progress at a glance.
class _MonthlyPlanCard extends StatelessWidget {
  const _MonthlyPlanCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider>().profile;
    final provider = context.watch<ExerciseProvider>();
    final view = monthlyPlanFor(profile, provider.chosenLevel);
    final accent = AppColors.accentOf(context);
    final today = nextPlanDay(view.days, provider.monthlyCompleted);
    final subtitle = provider.monthlyStarted
        ? 'Day $today/$planLength · ${view.level.label}'
        : 'Suggested for you: ${view.suggestion.level.label}';

    return InkWell(
      key: const Key('monthlyPlanCard'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.cardOf(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withValues(alpha: 0.5)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: accent.withValues(alpha: 0.14), shape: BoxShape.circle),
              child: Icon(Icons.calendar_month_rounded, color: accent, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '30-Day Monthly Plan',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle, style: AppTextStyles.body),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.textMutedOf(context)),
          ],
        ),
      ),
    );
  }
}
