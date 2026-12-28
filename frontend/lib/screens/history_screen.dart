import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/history_data.dart';
import '../models/log_entry.dart';
import '../models/user_profile.dart';
import '../navigation/route_names.dart';
import '../providers/dashboard_provider.dart';
import '../providers/history_provider.dart';
import '../providers/profile_provider.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/history_aggregation.dart';
import '../utils/nutrient_insight.dart';
import '../widgets/brand_motion.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/initials_avatar.dart';
import '../widgets/log_entry_card.dart';
import '../widgets/weekly_progress_chart.dart';
import '../widgets/log_choice_sheet.dart';
import 'exercise_screen.dart';
import 'profile_screen.dart';

/// How many trailing days the Weekly Progress chart / Recent Logs cover.
const _historyWindowDays = 7;

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, this.mealService, this.tokenStorage});

  /// Injectable for tests — defaults to real [MealService]/
  /// [SecureTokenStorage] in production (same pattern as HomeScreen).
  final MealService? mealService;
  final TokenStorage? tokenStorage;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> with RouteAware {
  late final MealService _mealService = widget.mealService ?? MealService();
  late final TokenStorage _tokenStorage = widget.tokenStorage ?? SecureTokenStorage();

  LogStatus? _filter;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    mealsChanged.addListener(_loadHistory);
    _loadHistory();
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
    mealsChanged.removeListener(_loadHistory);
    super.dispose();
  }

  /// Refetch when a pushed route (e.g. Log -> Analyzing -> Confirm & Log)
  /// pops back to History, same reasoning as HomeScreen.didPopNext.
  @override
  void didPopNext() {
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final token = await _tokenStorage.readToken();
      if (token == null) {
        throw const AuthException('Please log in again.');
      }

      final meals = await _mealService.getMealsHistory(token: token, days: _historyWindowDays);
      if (!mounted) return;

      final dashboardData = context.read<DashboardProvider>().data;
      context.read<HistoryProvider>().setData(
        buildHistoryData(
          meals: meals,
          calorieGoal: dashboardData.calorieGoal,
          proteinGoalG: dashboardData.proteinGoalG,
          carbsGoalG: dashboardData.carbsGoalG,
          fatsGoalG: dashboardData.fatsGoalG,
          days: _historyWindowDays,
        ),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _push(Widget screen, {String? name}) {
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

  Future<void> _openFilterSheet() async {
    final selected = await showModalBottomSheet<LogStatus?>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Filter logs', style: AppTextStyles.headingOf(context)),
              ),
            ),
            _FilterOption(label: 'All', selected: _filter == null, onTap: () => Navigator.pop(context, null)),
            _FilterOption(
              label: 'Within target range',
              selected: _filter == LogStatus.withinRange,
              onTap: () => Navigator.pop(context, LogStatus.withinRange),
            ),
            _FilterOption(
              label: 'Limit exceeded',
              selected: _filter == LogStatus.limitExceeded,
              onTap: () => Navigator.pop(context, LogStatus.limitExceeded),
            ),
            _FilterOption(
              label: 'Healthy streaks',
              selected: _filter == LogStatus.streak,
              onTap: () => Navigator.pop(context, LogStatus.streak),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    setState(() => _filter = selected);
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<HistoryProvider>().data;
    final profile = context.watch<ProfileProvider>().profile;
    final logs = _filter == null
        ? data.recentLogs
        : data.recentLogs.where((log) => log.status == _filter).toList();

    final nutrientAverages = calculateWeeklyNutrientAverages(
      days: data.days,
      proteinGoalG: data.proteinGoalG,
      carbsGoalG: data.carbsGoalG,
      fatsGoalG: data.fatsGoalG,
    );
    final insightMessage = nutrientInsightMessage(
      nutrientAverages,
      loggedDaysCount: data.loggedDaysCount,
    );

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: const LogChoiceFab(),
      bottomNavigationBar: AppBottomNav(
        current: AppTab.history,
        onHomeTap: () => Navigator.of(context).popUntil((route) => route.isFirst),
        onHistoryTap: () {},
        onExerciseTap: () => _push(
          ExerciseScreen(mealService: widget.mealService, tokenStorage: widget.tokenStorage),
        ),
        onProfileTap: () => _push(
          ProfileScreen(mealService: widget.mealService, tokenStorage: widget.tokenStorage),
          name: profileRouteName,
        ),
      ),
      body: SafeArea(bottom: false, child: _buildBody(context, data, profile, logs, insightMessage)),
    );
  }

  Widget _buildBody(
    BuildContext context,
    HistoryData data,
    UserProfile profile,
    List<LogEntry> logs,
    String? insightMessage,
  ) {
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
              const Icon(Icons.error_outline_rounded, color: AppColors.error, size: 40),
              const SizedBox(height: 12),
              Text(_errorMessage!, textAlign: TextAlign.center, style: AppTextStyles.bodyOf(context)),
              const SizedBox(height: 20),
              ElevatedButton(onPressed: _loadHistory, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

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
                      ProfileScreen(mealService: widget.mealService, tokenStorage: widget.tokenStorage),
                      name: profileRouteName,
                    ),
                    customBorder: const CircleBorder(),
                    child: InitialsAvatar(
                      name: profile.name,
                      size: 40,
                      photoBytes: context.watch<ProfileProvider>().photoBytes,
                    ),
                  ),
                ],
              ),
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Weekly Progress', style: AppTextStyles.headingOf(context)),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Weekly Average: ${data.weeklyAverageKcal} kcal/day',
                            style: AppTextStyles.bodyOf(context),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'GOAL: ${data.goalKcal}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    WeeklyProgressChart(days: data.days, goalKcal: data.goalKcal),
                  ],
                ),
              ),
              if (insightMessage != null) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.info_outline_rounded, color: AppColors.warning, size: 20),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'NUTRIENT INSIGHT',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.warning,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              insightMessage,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimaryOf(context),
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Recent Logs',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  InkWell(
                    onTap: _openFilterSheet,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                      child: Row(
                        children: [
                          Text(
                            _filter == null ? 'Filter' : 'Filtered',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.filter_list_rounded, color: AppColors.primary, size: 20),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (logs.isEmpty && data.recentLogs.isEmpty)
                // Nothing logged this week at all: say so, and offer the
                // way in (a new user used to see "No logs match this filter."
                // with no filter set).
                Padding(
                  key: const Key('history-empty'),
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Column(
                      children: [
                        Text(
                          'No meals logged in the last 7 days.',
                          textAlign: TextAlign.center,
                          style: AppTextStyles.bodyOf(context),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          key: const Key('history-log-meal'),
                          onPressed: () => showLogChoiceSheet(context, tokenStorage: widget.tokenStorage),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Log a meal'),
                        ),
                      ],
                    ),
                  ),
                )
              else if (logs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text('No logs match this filter.', style: AppTextStyles.bodyOf(context)),
                  ),
                )
              else
                for (final log in logs) ...[
                  LogEntryCard(entry: log),
                  const SizedBox(height: 12),
                ],
              const SizedBox(height: 64), // clears the FAB/nav bar
            ],
          ),
        );
  }
}

class _FilterOption extends StatelessWidget {
  const _FilterOption({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      title: Text(
        label,
        style: TextStyle(
          fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
          color: selected ? AppColors.primary : AppColors.textPrimaryOf(context),
        ),
      ),
      trailing: selected ? const Icon(Icons.check_rounded, color: AppColors.primary) : null,
    );
  }
}
