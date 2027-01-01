import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../navigation/route_names.dart';
import '../providers/dashboard_provider.dart';
import '../providers/exercise_provider.dart';
import '../providers/history_provider.dart';
import '../providers/insights_provider.dart';
import '../providers/profile_provider.dart';
import '../providers/reminders_provider.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/notification_actions.dart';
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../services/user_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/birthday.dart';
import '../utils/health_metrics.dart';
import '../utils/history_aggregation.dart';
import '../utils/meal_aggregation.dart';
import '../utils/monthly_plan.dart';
import '../utils/weekly_consistency.dart';
import '../widgets/brand_motion.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/calorie_ring.dart';
import '../widgets/initials_avatar.dart';
import '../widgets/insight_toast_stack.dart';
import '../widgets/log_choice_sheet.dart';
import '../widgets/macro_progress_bar.dart';
import '../widgets/meal_card.dart';
import '../widgets/weekly_consistency_card.dart';
import 'exercise_screen.dart';
import 'history_screen.dart';
import 'insights_screen.dart';
import 'profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.userService, this.tokenStorage, this.mealService});

  /// Injectable for tests — defaults to real [UserService]/
  /// [SecureTokenStorage]/[MealService] in production.
  final UserService? userService;
  final TokenStorage? tokenStorage;
  final MealService? mealService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with RouteAware {
  late final UserService _userService = widget.userService ?? UserService();
  late final TokenStorage _tokenStorage =
      widget.tokenStorage ?? SecureTokenStorage();
  late final MealService _mealService = widget.mealService ?? MealService();

  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    mealsChanged.addListener(_loadDashboard);
    pendingNotificationIntent.addListener(_onNotificationIntent);
    _loadDashboard();
    // A notification tap that came before Home was on screen.
    WidgetsBinding.instance.addPostFrameCallback((_) => _onNotificationIntent());
  }

  /// The workout reminder was tapped: open the Exercise tab (its "Start
  /// workout" button also starts today's workout).
  void _onNotificationIntent() {
    final intent = pendingNotificationIntent.value;
    if (intent == null || !mounted) return;
    pendingNotificationIntent.value = null;
    Navigator.of(context).popUntil((route) => route.isFirst);
    _push(
      context,
      ExerciseScreen(
        mealService: _mealService,
        tokenStorage: _tokenStorage,
        autoStart: intent == NotificationIntent.startWorkout,
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<void>) {
      routeObserver.subscribe(this, route);
    }
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    mealsChanged.removeListener(_loadDashboard);
    pendingNotificationIntent.removeListener(_onNotificationIntent);
    super.dispose();
  }

  /// Fires when a route pushed on top of Home gets popped and Home
  /// becomes visible again (e.g. Log -> Analyzing -> Confirm & Log ->
  /// back to Home after logging a meal) — refetch so the new meal and
  /// updated totals show up without needing an app restart.
  @override
  void didPopNext() {
    _loadDashboard();
  }

  /// Fetches the saved profile photo once per session. A failure is
  /// ignored (initials show instead) and retried on the next Home load.
  Future<void> _loadProfilePhoto(String token) async {
    try {
      final bytes = await _userService.getProfilePhoto(token: token);
      if (!mounted) return;
      final profile = context.read<ProfileProvider>();
      if (bytes == null) {
        profile.clearProfilePhoto();
      } else {
        profile.setProfilePhoto(bytes);
      }
    } catch (e) {
      debugPrint('Could not load profile photo: $e');
    }
  }

  Future<void> _loadDashboard() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final token = await _tokenStorage.readToken();
      if (token == null) {
        throw const AuthException('Please log in again.');
      }

      final profileData = await _userService.getMe(token: token);
      if (!mounted) return;

      final profile = context.read<ProfileProvider>()..applyBackendProfile(profileData);
      if (!profile.photoFetched) unawaited(_loadProfilePhoto(token));

      final dashboard = context.read<DashboardProvider>()
        ..setUserName(profileData.name);
      if (profileData.customCalorieGoal != null) {
        // Edit Stats -> Daily Calorie Goal "CUSTOM", saved on the account.
        dashboard.setCalorieGoal(profileData.customCalorieGoal!);
      } else if (profileData.heightCm != null &&
          profileData.weightKg != null &&
          profileData.targetWeightKg != null &&
          profileData.age != null &&
          profileData.gender != null &&
          profileData.goal != null) {
        final calorieGoal = calculateCalorieGoal(
          heightCm: profileData.heightCm!,
          weightKg: profileData.weightKg!,
          targetWeightKg: profileData.targetWeightKg!,
          age: profileData.age!,
          gender: profileData.gender!,
          goal: profileData.goal!,
          activityLevel: activityLevelFromStorage(profileData.activityLevel),
        );
        dashboard.setCalorieGoal(calorieGoal.round());
      }

      final mealsForDate = await _mealService.getMealsForDate(token: token);
      if (!mounted) return;
      dashboard.applyMealsForToday(
        caloriesConsumed: mealsForDate.totals.calories.round(),
        carbsConsumedG: mealsForDate.totals.carbs.round(),
        proteinConsumedG: mealsForDate.totals.protein.round(),
        fatsConsumedG: mealsForDate.totals.fats.round(),
        mealCards: aggregateMealCards(
          meals: mealsForDate.meals,
          calorieGoal: dashboard.data.calorieGoal,
        ),
      );

      // Last 7 PKT days, grouped per-day (same helper the History screen
      // uses) — feeds the "Weekly Consistency" card.
      final historyMeals = await _mealService.getMealsHistory(token: token, days: 7);
      if (!mounted) return;
      context.read<HistoryProvider>().setData(
        buildHistoryData(
          meals: historyMeals,
          calorieGoal: dashboard.data.calorieGoal,
          proteinGoalG: dashboard.data.proteinGoalG,
          carbsGoalG: dashboard.data.carbsGoalG,
          fatsGoalG: dashboard.data.fatsGoalG,
          days: 7,
        ),
      );

      // Fire-and-forget — the Home "Insights" section fills in when this
      // resolves; no need to block the dashboard render on it. Re-runs on
      // didPopNext too, so logging a meal refreshes the insights.
      unawaited(context.read<InsightsProvider>().load());
      // Exercise progress (30-day plan and workouts) — once
      // per session; it only changes when the user changes it.
      unawaited(context.read<ExerciseProvider>().ensureLoaded());
      // Also re-schedules the phone's reminder notifications from the account.
      unawaited(context.read<RemindersProvider>().ensureLoaded());
      // Keeps the yearly birthday wish on this phone in step with the
      // account (no permission prompt here — Setup / Profile ask for it).
      unawaited(
        context.read<RemindersProvider>().syncBirthday(
          dateOfBirth: profileData.dateOfBirth,
          name: profileData.name,
        ),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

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
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: LogChoiceFab(tokenStorage: _tokenStorage),
      bottomNavigationBar: AppBottomNav(
        current: AppTab.home,
        onHomeTap: () {},
        onHistoryTap: () => _push(
          context,
          HistoryScreen(mealService: _mealService, tokenStorage: _tokenStorage),
        ),
        onExerciseTap: () => _push(
          context,
          ExerciseScreen(mealService: _mealService, tokenStorage: _tokenStorage),
        ),
        onProfileTap: () => _push(
          context,
          ProfileScreen(mealService: _mealService, tokenStorage: _tokenStorage),
          name: profileRouteName,
        ),
      ),
      body: SafeArea(bottom: false, child: _buildBody(context)),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: AppColors.error,
                size: 40,
              ),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyOf(context),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _loadDashboard,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final data = context.watch<DashboardProvider>().data;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const NutrixWordmark(),
              InkWell(
                onTap: () => _push(
                  context,
                  ProfileScreen(mealService: _mealService, tokenStorage: _tokenStorage),
                  name: profileRouteName,
                ),
                customBorder: const CircleBorder(),
                child: InitialsAvatar(
                  name: data.userName,
                  size: 40,
                  photoBytes: context.watch<ProfileProvider>().photoBytes,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Hi ${data.userName}!', style: AppTextStyles.headingOf(context)),
          const SizedBox(height: 4),
          Text(data.dateLabel, style: AppTextStyles.bodyOf(context)),
          const SizedBox(height: 20),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.cardOf(context),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                // The ring gets smaller on narrow phones (320-360px) so
                // "Goal" / "Consumed" always keep room for one line each.
                LayoutBuilder(
                  builder: (context, box) {
                    final ringSize = (box.maxWidth - 2 * _goalStatMinWidth).clamp(110.0, 160.0);
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: _GoalStat(
                            label: 'Goal',
                            value: '${data.calorieGoal}\nkcal',
                          ),
                        ),
                        CalorieRing(
                          goal: data.calorieGoal,
                          consumed: data.caloriesConsumed,
                          size: ringSize,
                        ),
                        Expanded(
                          child: _GoalStat(
                            label: 'Consumed',
                            value: '${data.caloriesConsumed}\nkcal',
                            alignEnd: true,
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 28),
                MacroProgressBar(
                  label: 'Carbs',
                  consumedG: data.carbsConsumedG,
                  goalG: data.carbsGoalG,
                  color: const Color(0xFF3B82F6),
                ),
                const SizedBox(height: 14),
                MacroProgressBar(
                  label: 'Protein',
                  consumedG: data.proteinConsumedG,
                  goalG: data.proteinGoalG,
                  color: AppColors.primary,
                ),
                const SizedBox(height: 14),
                MacroProgressBar(
                  label: 'Fats',
                  consumedG: data.fatsConsumedG,
                  goalG: data.fatsGoalG,
                  color: const Color(0xFFF5A623),
                ),
              ],
            ),
          ),
          if (data.caloriesConsumed > data.calorieGoal) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, color: AppColors.error, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      "You've exceeded today's calorie goal by "
                      '${data.caloriesConsumed - data.calorieGoal} kcal.',
                      style: const TextStyle(
                        color: AppColors.error,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const _BirthdayCard(),
          if (data.achievementMessage != null) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 16,
                    backgroundColor: Colors.white24,
                    child: Icon(
                      Icons.star_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      data.achievementMessage!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          Builder(
            builder: (context) {
              final historyDays = context.watch<HistoryProvider>().data.days;
              if (historyDays.isEmpty) return const SizedBox.shrink();
              return Column(
                children: [
                  const SizedBox(height: 16),
                  WeeklyConsistencyCard(
                    consistency: buildWeeklyConsistency(
                      days: historyDays,
                      calorieGoal: data.calorieGoal,
                    ),
                  ),
                ],
              );
            },
          ),
          Builder(
            builder: (context) {
              final profile = context.watch<ProfileProvider>().profile;
              final exercise = context.watch<ExerciseProvider>();
              final view = exercise.planFor(profile);
              final today = nextPlanDay(view.days, exercise.monthlyCompleted);
              final todayPlan = view.days[today - 1];
              final accent = AppColors.accentOf(context);
              final complete = isPlanComplete(view.days, exercise.monthlyCompleted);
              final title = complete
                  ? 'Monthly plan complete'
                  : exercise.monthlyStarted
                      ? 'Workout · Day $today/$planLength · ${todayPlan.focus}'
                      : '30-Day Plan · ${view.suggestion.level.label} suggested';
              final names = todayPlan.exercises.map((e) => e.name).toList();
              final sub = complete
                  ? 'Tap to start a new month'
                  : '${names.take(2).join(', ')}${names.length > 2 ? ' +${names.length - 2}' : ''}'
                      ' · ${estimatedMinutes(view.level, names.length)} min';
              return Padding(
                padding: const EdgeInsets.only(top: 16),
                child: InkWell(
                  key: const Key('homeMonthlyPlanPreview'),
                  onTap: () => _push(
                    context,
                    ExerciseScreen(mealService: _mealService, tokenStorage: _tokenStorage),
                  ),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.cardOf(context),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.borderOf(context)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), shape: BoxShape.circle),
                          child: Icon(Icons.fitness_center_rounded, size: 16, color: accent),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimaryOf(context),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                sub,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11.5, color: AppColors.textSecondaryOf(context)),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textMutedOf(context)),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          Builder(
            builder: (context) {
              final insightsProvider = context.watch<InsightsProvider>();
              final all = insightsProvider.insights;
              if (all.isEmpty) return const SizedBox.shrink();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Insights',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),
                      TextButton(
                          onPressed: () => _push(
                            context,
                            InsightsScreen(
                              mealService: _mealService,
                              tokenStorage: _tokenStorage,
                            ),
                          ),
                          style: TextButton.styleFrom(overlayColor: Colors.transparent, 
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(0, 0),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('See all'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // A toast stack: tap to spread all the insights out.
                  InsightToastStack(insights: all),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          Text(
            "Today's Meals",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimaryOf(context),
            ),
          ),
          const SizedBox(height: 12),
          for (final meal in data.meals) ...[
            MealCard(
              meal: meal,
              // Same "+" choice sheet as the bottom-nav FAB, but with this
              // card's meal type carried through whichever path is picked.
              onAddPressed: () => showLogChoiceSheet(
                context,
                mealType: meal.mealType,
                tokenStorage: _tokenStorage,
              ),
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 64), // clears the FAB/nav bar
        ],
      ),
    );
  }
}

/// Room each side of the calorie ring needs for "Consumed" on one line.
const double _goalStatMinWidth = 72;

class _GoalStat extends StatelessWidget {
  const _GoalStat({
    required this.label,
    required this.value,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        // Never break a word in the middle ("Consume/d"): shrink instead.
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondaryOf(context),
            ),
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
          child: Text(
            value,
            textAlign: alignEnd ? TextAlign.end : TextAlign.start,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
              height: 1.2,
            ),
          ),
        ),
      ],
    );
  }
}

/// "Happy Birthday" card at the top of Home, shown only on the user's
/// birthday (from the date of birth saved in Setup / Profile).
class _BirthdayCard extends StatelessWidget {
  const _BirthdayCard();

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider>().profile;
    final dob = profile.dateOfBirth;
    if (dob == null || !isBirthdayOn(dob, DateTime.now())) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        key: const Key('birthday-card'),
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFFE11D74), Color(0xFFF59E0B)]),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            const CircleAvatar(
              radius: 20,
              backgroundColor: Colors.white24,
              child: Icon(Icons.cake_rounded, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Happy Birthday, ${firstNameOf(profile.name)}!',
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Wishing you a healthy and happy year ahead. Enjoy your day, a treat today is fine!',
                    style: TextStyle(color: Colors.white, fontSize: 13, height: 1.3),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
