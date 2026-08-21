import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/profile_provider.dart';
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../services/user_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/settings_row.dart';
import 'change_email_screen.dart';
import 'change_password_screen.dart';
import 'history_screen.dart';
import 'log_screen.dart';
import 'nutribot_screen.dart';

class AccountSecurityScreen extends StatelessWidget {
  const AccountSecurityScreen({
    super.key,
    this.mealService,
    this.tokenStorage,
    this.userService,
  });

  /// Forwarded to History/NutriBot (which eager-fetch on open), same
  /// reasoning as HomeScreen's own DI chain. [userService] is also
  /// forwarded on to Change Email/Change Password, which call the backend
  /// directly (2026-08-22).
  final MealService? mealService;
  final TokenStorage? tokenStorage;
  final UserService? userService;

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, animation, __) => screen,
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  void _comingSoon(BuildContext context, String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$feature coming soon')),
    );
  }

  Future<void> _confirmDeleteAccount(BuildContext context) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete Account',
      message:
          'This action is permanent and cannot be undone. Are you sure you want to delete your account?',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Backend integration comes in Phase 4.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider>().profile;

    return Scaffold(
      backgroundColor: AppColors.surface,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: FloatingActionButton(
        onPressed: () => _push(context, const LogScreen()),
        backgroundColor: AppColors.primary,
        shape: const CircleBorder(),
        child: const Icon(Icons.camera_alt_rounded, color: Colors.white),
      ),
      bottomNavigationBar: AppBottomNav(
        current: AppTab.profile,
        onHomeTap: () => Navigator.of(context).popUntil((route) => route.isFirst),
        onHistoryTap: () => _push(
          context,
          HistoryScreen(mealService: mealService, tokenStorage: tokenStorage),
        ),
        onNutriBotTap: () => _push(
          context,
          NutriBotScreen(mealService: mealService, tokenStorage: tokenStorage),
        ),
        onProfileTap: () => Navigator.of(context).pop(),
      ),
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
                  ),
                  const Expanded(
                    child: Text(
                      'Account & Security',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => Navigator.of(context).pop(),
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
              const SizedBox(height: 8),
              const Text(
                'ACCOUNT',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 10),
              _SectionCard(
                children: [
                  SettingsRow(
                    icon: Icons.mail_outline_rounded,
                    title: 'Change Email',
                    subtitle: profile.email,
                    trailing: const SettingsChevron(),
                    onTap: () => _push(
                      context,
                      ChangeEmailScreen(
                        mealService: mealService,
                        tokenStorage: tokenStorage,
                        userService: userService,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Text(
                'SECURITY',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 10),
              _SectionCard(
                children: [
                  SettingsRow(
                    icon: Icons.lock_outline_rounded,
                    title: 'Change Password',
                    subtitle: 'Last updated 3 months ago',
                    trailing: const SettingsChevron(),
                    onTap: () => _push(
                      context,
                      ChangePasswordScreen(
                        mealService: mealService,
                        tokenStorage: tokenStorage,
                        userService: userService,
                      ),
                    ),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  Consumer<ProfileProvider>(
                    builder: (context, provider, _) => SettingsRow(
                      icon: Icons.verified_user_outlined,
                      title: 'Two-Factor Authentication',
                      subtitle: 'Add an extra layer of security',
                      trailing: Switch(
                        value: provider.profile.twoFactorEnabled,
                        activeTrackColor: AppColors.primary,
                        onChanged: provider.setTwoFactorEnabled,
                      ),
                    ),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  Consumer<ProfileProvider>(
                    builder: (context, provider, _) => SettingsRow(
                      icon: Icons.fingerprint_rounded,
                      title: 'Face ID / Biometrics',
                      subtitle: 'Sign in securely with biometrics',
                      trailing: Switch(
                        value: provider.profile.biometricsEnabled,
                        activeTrackColor: AppColors.primary,
                        onChanged: provider.setBiometricsEnabled,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Text(
                'DATA',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 10),
              _SectionCard(
                children: [
                  SettingsRow(
                    icon: Icons.download_rounded,
                    title: 'Export Personal Data',
                    subtitle: 'Download a copy of your health logs',
                    trailing: const SettingsChevron(),
                    onTap: () => _comingSoon(context, 'Exporting your data'),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  SettingsRow(
                    icon: Icons.delete_outline_rounded,
                    title: 'Delete Account',
                    subtitle: 'This action is permanent and cannot be undone',
                    titleColor: AppColors.error,
                    iconBackgroundColor: const Color(0xFFFCE8E8),
                    iconColor: AppColors.error,
                    onTap: () => _confirmDeleteAccount(context),
                  ),
                ],
              ),
              const SizedBox(height: 64), // clears the FAB/nav bar
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(children: children),
    );
  }
}
