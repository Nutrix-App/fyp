import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../navigation/route_names.dart';
import '../providers/insights_provider.dart';
import '../providers/profile_provider.dart';
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/initials_avatar.dart';
import '../widgets/insight_card.dart';
import 'history_screen.dart';
import 'log_screen.dart';
import 'profile_screen.dart';

/// The "Insights" tab (was the NutriBot chat placeholder). Rule-based
/// nutrition suggestions from `GET /api/insights` — the backend compares
/// the user's logged meals against their calorie/macro goals with plain
/// threshold rules (no chat, no AI) and returns a short list of cards.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key, this.mealService, this.tokenStorage});

  /// Forwarded to History/Profile (which eager-fetch on open), same DI
  /// chain as the other tab screens — not used by this screen itself.
  final MealService? mealService;
  final TokenStorage? tokenStorage;

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  @override
  void initState() {
    super.initState();
    // Insights shift as the day's meals get logged — always refetch on
    // open rather than showing a cached list.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<InsightsProvider>().load();
    });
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
    final profile = context.watch<ProfileProvider>().profile;

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: FloatingActionButton(
        onPressed: () => _push(context, const LogScreen()),
        backgroundColor: AppColors.primary,
        shape: const CircleBorder(),
        child: const Icon(Icons.camera_alt_rounded, color: Colors.white),
      ),
      bottomNavigationBar: AppBottomNav(
        current: AppTab.insights,
        onHomeTap: () =>
            Navigator.of(context).popUntil((route) => route.isFirst),
        onHistoryTap: () => _push(
          context,
          HistoryScreen(
            mealService: widget.mealService,
            tokenStorage: widget.tokenStorage,
          ),
        ),
        onInsightsTap: () {},
        onProfileTap: () => _push(
          context,
          ProfileScreen(
            mealService: widget.mealService,
            tokenStorage: widget.tokenStorage,
          ),
          name: profileRouteName,
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Insights', style: AppTextStyles.logo),
                  InkWell(
                    onTap: () => _push(
                      context,
                      ProfileScreen(
                        mealService: widget.mealService,
                        tokenStorage: widget.tokenStorage,
                      ),
                    ),
                    customBorder: const CircleBorder(),
                    child: InitialsAvatar(
                      name: profile.name,
                      photoBytes: context.watch<ProfileProvider>().photoBytes,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: Text(
                'Based on the meals you\'ve logged',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondaryOf(context),
                ),
              ),
            ),
            Expanded(child: _InsightsBody(onRefresh: _handleRefresh)),
          ],
        ),
      ),
    );
  }

  Future<void> _handleRefresh() => context.read<InsightsProvider>().load();
}

class _InsightsBody extends StatelessWidget {
  const _InsightsBody({required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<InsightsProvider>();

    // First load (or the brief `initial` window before the post-frame
    // fetch kicks off) — nothing to show yet.
    if (!provider.hasData &&
        (provider.status == InsightsStatus.loading ||
            provider.status == InsightsStatus.initial)) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.status == InsightsStatus.error && !provider.hasData) {
      return _ErrorState(
        message: provider.errorMessage ?? 'Could not load insights.',
        onRetry: onRefresh,
      );
    }

    final insights = provider.insights;
    if (insights.isEmpty) {
      return _EmptyState(onRefresh: onRefresh);
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      color: AppColors.accentOf(context),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 96),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: insights.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, index) => InsightCard(insight: insights[index]),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: AppColors.accentOf(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          Icon(
            Icons.lightbulb_outline_rounded,
            size: 44,
            color: AppColors.textMutedOf(context),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              "You're all on track — nothing to flag right now.",
              textAlign: TextAlign.center,
              style: AppTextStyles.body,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, color: AppColors.error, size: 40),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: AppTextStyles.body),
            const SizedBox(height: 20),
            ElevatedButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
