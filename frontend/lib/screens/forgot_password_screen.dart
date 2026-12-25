import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/brand_motion.dart';
import '../widgets/app_text_field.dart';
import '../widgets/auth_error_banner.dart';
import '../widgets/loading_button_child.dart';

/// Figma's design shows a "Send Reset Link" flow, but the backend (Phase 1)
/// is OTP-based: POST /api/auth/forgot-password emails a code, then
/// POST /api/auth/reset-password takes {email, otp, newPassword}. So this
/// screen implements that as a 2-step flow inside one route instead of the
/// single-step link-based design.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.authService});

  /// Injectable for tests — defaults to a real [AuthService] in production.
  final AuthService? authService;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

enum _Step { email, reset }

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  _Step _step = _Step.email;

  final _emailFormKey = GlobalKey<FormState>();
  final _resetFormKey = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;

  // An email the server said isn't registered: shown in red under the field
  // until a different email is typed.
  String? _notFoundEmail;
  String? _notFoundMessage;
  // Any other failure sending the code (no connection, server error).
  String? _sendError;

  late final AuthService _authService = widget.authService ?? AuthService();

  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _otpRegex = RegExp(r'^\d{6}$');

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) return 'Email is required';
    if (!_emailRegex.hasMatch(value.trim())) return 'Enter a valid email address';
    if (_notFoundEmail != null && value.trim() == _notFoundEmail) return _notFoundMessage;
    return null;
  }

  String? _validateOtp(String? value) {
    if (value == null || value.trim().isEmpty) return 'Enter the 6-digit code';
    if (!_otpRegex.hasMatch(value.trim())) return 'Code must be 6 digits';
    return null;
  }

  String? _validateNewPassword(String? value) {
    if (value == null || value.isEmpty) return 'Password is required';
    if (value.length < 8) return 'Password must be at least 8 characters';
    return null;
  }

  String? _validateConfirmPassword(String? value) {
    if (value == null || value.isEmpty) return 'Please confirm your password';
    if (value != _newPasswordController.text) return 'Passwords do not match';
    return null;
  }

  Future<void> _onSendOtpPressed() async {
    setState(() => _sendError = null);
    if (!_emailFormKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    final email = _emailController.text.trim();
    try {
      final message = await _authService.forgotPassword(email: email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      setState(() => _step = _Step.reset);
    } on AuthException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 404) {
        // Not registered: shown in red under the email, on this screen.
        _notFoundEmail = email;
        _notFoundMessage = e.message;
        _emailFormKey.currentState!.validate();
      } else {
        setState(() => _sendError = e.message);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _onResetPasswordPressed() async {
    if (!_resetFormKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    try {
      final message = await _authService.resetPassword(
        email: _emailController.text.trim(),
        otp: _otpController.text.trim(),
        newPassword: _newPasswordController.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      // canPop is only true on the email step (see PopScope below) — flip
      // back to it first so the pop this triggers is actually allowed to
      // leave the screen, once that rebuild has landed.
      setState(() => _step = _Step.email);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onBackPressed() {
    if (_step == _Step.reset) {
      setState(() => _step = _Step.email);
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == _Step.email,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _step == _Step.reset) {
          setState(() => _step = _Step.email);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.scaffoldBg(context),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: _onBackPressed,
                      icon: const Icon(Icons.arrow_back_rounded, color: AppColors.primary),
                    ),
                    const Expanded(
                      child: Center(child: NutrixWordmark()),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0.06, 0),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: _step == _Step.email ? _buildEmailStep() : _buildResetStep(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmailStep() {
    return Form(
      key: _emailFormKey,
      child: Column(
        key: const ValueKey('email-step'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 170,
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
          const SizedBox(height: 24),
          Text('Reset Password', style: AppTextStyles.headingOf(context)),
          const SizedBox(height: 8),
          Text(
            "Enter your registered email address and we'll send you a one-time code.",
            style: AppTextStyles.bodyOf(context),
          ),
          const SizedBox(height: 24),
          AppTextField(
            label: 'Email Address',
            hint: 'example@nutrix.com',
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            validator: _validateEmail,
            suffixIcon: Icon(Icons.mail_outline_rounded, color: AppColors.textMutedOf(context), size: 20),
          ),
          const SizedBox(height: 24),
          AuthErrorBanner(message: _sendError),
          ElevatedButton(
            onPressed: _isLoading ? null : _onSendOtpPressed,
            child: LoadingButtonChild(
              isLoading: _isLoading,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Text('Send OTP'),
                  SizedBox(width: 8),
                  Icon(Icons.send_rounded, size: 18),
                ],
              ),
            ),
          ),
          const SizedBox(height: 28),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.verified_user_outlined, size: 15, color: AppColors.textMutedOf(context)),
              SizedBox(width: 4),
              Text('Secure', style: TextStyle(fontSize: 12, color: AppColors.textMutedOf(context))),
              SizedBox(width: 16),
              Icon(Icons.support_agent_rounded, size: 15, color: AppColors.textMutedOf(context)),
              SizedBox(width: 4),
              Text('24/7 Support', style: TextStyle(fontSize: 12, color: AppColors.textMutedOf(context))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildResetStep() {
    return Form(
      key: _resetFormKey,
      child: Column(
        key: const ValueKey('reset-step'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Text('Enter Code & New Password', style: AppTextStyles.headingOf(context)),
          const SizedBox(height: 8),
          Text(
            'We sent a 6-digit code to ${_emailController.text.trim()}. Enter it below with your new password.',
            style: AppTextStyles.bodyOf(context),
          ),
          const SizedBox(height: 24),
          AppTextField(
            label: 'Verification Code',
            hint: '6-digit code',
            controller: _otpController,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            validator: _validateOtp,
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'New Password',
            hint: 'At least 8 characters',
            controller: _newPasswordController,
            obscureText: _obscureNewPassword,
            textInputAction: TextInputAction.next,
            validator: _validateNewPassword,
            suffixIcon: IconButton(
              icon: Icon(
                _obscureNewPassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                color: AppColors.textMutedOf(context),
                size: 20,
              ),
              onPressed: () => setState(() => _obscureNewPassword = !_obscureNewPassword),
            ),
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'Confirm New Password',
            hint: 'Re-enter your new password',
            controller: _confirmPasswordController,
            obscureText: _obscureConfirmPassword,
            textInputAction: TextInputAction.done,
            validator: _validateConfirmPassword,
            suffixIcon: IconButton(
              icon: Icon(
                _obscureConfirmPassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                color: AppColors.textMutedOf(context),
                size: 20,
              ),
              onPressed: () =>
                  setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _isLoading ? null : _onResetPasswordPressed,
            child: LoadingButtonChild(
              isLoading: _isLoading,
              child: const Text('Reset Password'),
            ),
          ),
        ],
      ),
    );
  }
}
