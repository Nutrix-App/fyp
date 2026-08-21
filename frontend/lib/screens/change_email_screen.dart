import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../navigation/route_names.dart';
import '../providers/profile_provider.dart';
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_text_field.dart';
import 'history_screen.dart';
import 'log_screen.dart';
import 'nutribot_screen.dart';

class ChangeEmailScreen extends StatefulWidget {
  const ChangeEmailScreen({super.key, this.mealService, this.tokenStorage});

  /// Forwarded to History/NutriBot (which eager-fetch on open), same
  /// reasoning as HomeScreen's own DI chain.
  final MealService? mealService;
  final TokenStorage? tokenStorage;

  @override
  State<ChangeEmailScreen> createState() => _ChangeEmailScreenState();
}

class _ChangeEmailScreenState extends State<ChangeEmailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _newEmailController = TextEditingController();
  final _passwordController = TextEditingController();

  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    _newEmailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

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

  String? _validateNewEmail(String? value, String currentEmail) {
    if (value == null || value.trim().isEmpty) return 'Email is required';
    if (!_emailRegex.hasMatch(value.trim())) return 'Enter a valid email address';
    if (value.trim().toLowerCase() == currentEmail.toLowerCase()) {
      return 'This is already your current email';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return 'Enter your current password to confirm';
    return null;
  }

  void _updateEmail(ProfileProvider provider) {
    if (!_formKey.currentState!.validate()) return;

    provider.updateEmail(_newEmailController.text.trim());
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Looks good! Backend integration comes in Phase 4.')),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProfileProvider>();
    final profile = provider.profile;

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
          HistoryScreen(mealService: widget.mealService, tokenStorage: widget.tokenStorage),
        ),
        onNutriBotTap: () => _push(
          context,
          NutriBotScreen(mealService: widget.mealService, tokenStorage: widget.tokenStorage),
        ),
        onProfileTap: () =>
            Navigator.of(context).popUntil((route) => route.settings.name == profileRouteName),
      ),
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back_rounded, color: AppColors.primary),
                    ),
                    const Expanded(
                      child: Text(
                        'Change Email',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  height: 160,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppColors.primaryLight, Color(0xFFDCEEE4)],
                    ),
                  ),
                  child: const Center(
                    child: Icon(Icons.mark_email_read_rounded, color: AppColors.primary, size: 56),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Update your email address to keep your account secure and stay connected with your personalized health insights.',
                  style: AppTextStyles.body,
                ),
                const SizedBox(height: 20),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'CURRENT EMAIL',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Icons.alternate_email_rounded, color: AppColors.textMuted, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              profile.email,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                AppTextField(
                  label: 'New Email Address',
                  hint: 'e.g. name@example.com',
                  controller: _newEmailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  validator: (value) => _validateNewEmail(value, profile.email),
                  suffixIcon: const Icon(Icons.mail_outline_rounded, color: AppColors.textMuted, size: 20),
                ),
                const SizedBox(height: 16),
                AppTextField(
                  label: 'Current Password',
                  hint: 'Enter your current password',
                  controller: _passwordController,
                  obscureText: true,
                  textInputAction: TextInputAction.done,
                  validator: _validatePassword,
                  suffixIcon: const Icon(Icons.lock_outline_rounded, color: AppColors.textMuted, size: 20),
                ),
                const SizedBox(height: 10),
                const Text(
                  'A verification link will be sent to your new email address.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () => _updateEmail(provider),
                  child: const Text('Update Email'),
                ),
                const SizedBox(height: 64), // clears the FAB/nav bar
              ],
            ),
          ),
        ),
      ),
    );
  }
}
