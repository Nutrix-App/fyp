import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../navigation/route_names.dart';
import '../providers/profile_provider.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../services/user_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_text_field.dart';
import '../widgets/auth_error_banner.dart';
import '../widgets/loading_button_child.dart';
import 'history_screen.dart';
import 'log_screen.dart';
import 'insights_screen.dart';

class ChangeEmailScreen extends StatefulWidget {
  const ChangeEmailScreen({
    super.key,
    this.mealService,
    this.tokenStorage,
    this.userService,
  });

  /// Forwarded to History/Insights (which eager-fetch on open), same
  /// reasoning as HomeScreen's own DI chain. [userService]/[tokenStorage]
  /// are also used directly here now, for the real `PUT /api/users/email`
  /// call (2026-08-22) — same injectable pattern as auth screens.
  final MealService? mealService;
  final TokenStorage? tokenStorage;
  final UserService? userService;

  @override
  State<ChangeEmailScreen> createState() => _ChangeEmailScreenState();
}

class _ChangeEmailScreenState extends State<ChangeEmailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _newEmailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLoading = false;
  String? _errorMessage;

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

  Future<void> _updateEmail(ProfileProvider provider) async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final storage = widget.tokenStorage ?? SecureTokenStorage();
      final token = await storage.readToken();
      if (token == null) {
        throw const AuthException('Please log in again.');
      }

      final updated = await (widget.userService ?? UserService()).changeEmail(
        token: token,
        currentPassword: _passwordController.text,
        newEmail: _newEmailController.text.trim(),
      );

      if (!mounted) return;
      provider.updateEmail(updated.email);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF16A34A),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          content: const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: Colors.white),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Email updated successfully',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (!mounted) return;
      Navigator.of(context).pop();
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProfileProvider>();
    final profile = provider.profile;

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
        current: AppTab.profile,
        onHomeTap: () => Navigator.of(context).popUntil((route) => route.isFirst),
        onHistoryTap: () => _push(
          context,
          HistoryScreen(mealService: widget.mealService, tokenStorage: widget.tokenStorage),
        ),
        onInsightsTap: () => _push(
          context,
          InsightsScreen(mealService: widget.mealService, tokenStorage: widget.tokenStorage),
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
                    color: AppColors.cardOf(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.borderOf(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CURRENT EMAIL',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondaryOf(context),
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Icons.alternate_email_rounded, color: AppColors.textMutedOf(context), size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              profile.email,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimaryOf(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                AuthErrorBanner(message: _errorMessage),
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
                Text(
                  'Your email will be updated immediately after confirming your password.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textMutedOf(context)),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _isLoading ? null : () => _updateEmail(provider),
                  child: LoadingButtonChild(
                    isLoading: _isLoading,
                    child: const Text('Update Email'),
                  ),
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
