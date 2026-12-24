import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/insights_provider.dart';
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/insight_card.dart';

/// The full "Nutrition Insights" list. NOT a bottom-nav tab — it's a
/// standalone route pushed from the Home dashboard's "Insights" section
/// ("See all"). Rule-based nutrition suggestions from `GET /api/insights`:
/// the backend compares the user's logged meals against their
/// calorie/macro goals with plain threshold rules (no chat, no AI) and
/// returns a short list of cards.
///
/// The top-bar Back arrow pops straight back to Home (`Navigator.pop()`) —
/// this screen is always exactly one push deep, so nothing else can sit
/// in between.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key, this.mealService, this.tokenStorage});

  /// Kept for call-site symmetry with the tab screens (Home forwards its
  /// own instances) — not used by this screen itself.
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      // No bottom nav here, so keep clear of the phone's gesture bar too.
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 20, 0),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_rounded),
                    color: AppColors.textPrimaryOf(context),
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 4),
                  const Text('Insights', style: AppTextStyles.logo),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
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
              style: AppTextStyles.bodyOf(context),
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
            Text(message, textAlign: TextAlign.center, style: AppTextStyles.bodyOf(context)),
            const SizedBox(height: 20),
            ElevatedButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
