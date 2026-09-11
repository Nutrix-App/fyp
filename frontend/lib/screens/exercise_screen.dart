import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../navigation/route_names.dart';
import '../providers/profile_provider.dart';
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/initials_avatar.dart';
import '../widgets/log_choice_sheet.dart';
import 'history_screen.dart';
import 'profile_screen.dart';

/// Placeholder for the future "Exercise" feature — took over the bottom-nav
/// slot the NutriBot chat tab used to occupy (NutriBot is now a global
/// floating chat bubble, see CLAUDE.md). No real functionality yet.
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
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Exercise', style: AppTextStyles.logo),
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
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                children: [
                  Icon(
                    Icons.fitness_center_rounded,
                    size: 56,
                    color: AppColors.accentOf(context),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Exercise feature coming soon',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "We're building activity and workout tracking to pair with "
                    'your nutrition. Check back in a future update.',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.body,
                  ),
                ],
              ),
            ),
            const Spacer(flex: 2),
          ],
        ),
      ),
    );
  }
}
