import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/log_entry.dart';
import '../navigation/route_names.dart';
import '../providers/history_provider.dart';
import '../providers/profile_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/nutrient_insight.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/log_entry_card.dart';
import '../widgets/weekly_progress_chart.dart';
import 'log_screen.dart';
import 'nutribot_screen.dart';
import 'profile_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  LogStatus? _filter;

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
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Filter logs', style: AppTextStyles.heading),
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
    final insightMessage = nutrientInsightMessage(nutrientAverages);

    return Scaffold(
      backgroundColor: AppColors.surface,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: FloatingActionButton(
        onPressed: () => _push(const LogScreen()),
        backgroundColor: AppColors.primary,
        shape: const CircleBorder(),
        child: const Icon(Icons.camera_alt_rounded, color: Colors.white),
      ),
      bottomNavigationBar: AppBottomNav(
        current: AppTab.history,
        onHomeTap: () => Navigator.of(context).popUntil((route) => route.isFirst),
        onHistoryTap: () {},
        onNutriBotTap: () => _push(const NutriBotScreen()),
        onProfileTap: () => _push(const ProfileScreen(), name: profileRouteName),
      ),
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('NutriX', style: AppTextStyles.logo),
                  InkWell(
                    onTap: () => _push(const ProfileScreen(), name: profileRouteName),
                    customBorder: const CircleBorder(),
                    child: CircleAvatar(
                      radius: 20,
                      backgroundColor: AppColors.primaryLight,
                      child: Text(
                        profile.name.isNotEmpty ? profile.name[0].toUpperCase() : '?',
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.background,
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
                    const Text('Weekly Progress', style: AppTextStyles.heading),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Weekly Average: ${data.weeklyAverageKcal} kcal/day',
                            style: AppTextStyles.body,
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
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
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
                  const Text(
                    'Recent Logs',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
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
              if (logs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text('No logs match this filter.', style: AppTextStyles.body),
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
        ),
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
          color: selected ? AppColors.primary : AppColors.textPrimary,
        ),
      ),
      trailing: selected ? const Icon(Icons.check_rounded, color: AppColors.primary) : null,
    );
  }
}
