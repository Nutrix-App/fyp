import 'dart:async';

import 'package:flutter/material.dart';

import '../navigation/route_names.dart';
import '../services/auth_service.dart';
import '../services/google_auth_service.dart';
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../services/user_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_text_field.dart';
import '../widgets/auth_error_banner.dart';
import '../widgets/loading_button_child.dart';
import '../widgets/social_auth_row.dart';
import 'forgot_password_screen.dart';
import 'home_screen.dart';
import 'signup_screen.dart';
import 'user_setup_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    this.authService,
    this.tokenStorage,
    this.googleAuthService,
    this.userService,
    this.mealService,
  });

  /// Injectable for tests — defaults to real [AuthService]/
  /// [SecureTokenStorage]/[RealGoogleAuthService]/[UserService]/
  /// [MealService] in production. [userService]/[mealService] aren't used
  /// by this screen's own logic — they're forwarded to the
  /// [HomeScreen]/[UserSetupScreen] navigated to on success, so their
  /// backend calls use the same (test-controllable) instances.
  final AuthService? authService;
  final TokenStorage? tokenStorage;
  final GoogleAuthService? googleAuthService;
  final UserService? userService;
  final MealService? mealService;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _isGoogleLoading = false;
  String? _errorMessage;

  late final AuthService _authService = widget.authService ?? AuthService();
  late final TokenStorage _tokenStorage = widget.tokenStorage ?? SecureTokenStorage();
  late final GoogleAuthService _googleAuthService =
      widget.googleAuthService ?? RealGoogleAuthService();
  late final UserService _userService = widget.userService ?? UserService();
  late final MealService _mealService = widget.mealService ?? MealService();

  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// Web: ID tokens from Google's own button.
  StreamSubscription<String>? _googleWebSub;

  @override
  void initState() {
    super.initState();
    _googleWebSub = _googleAuthService.webIdTokens.listen(
      _onGoogleWebIdToken,
      onError: (Object _) => _onGoogleWebError(),
    );
  }

  @override
  void dispose() {
    _googleWebSub?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) return 'Email is required';
    if (!_emailRegex.hasMatch(value.trim())) return 'Enter a valid email address';
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return 'Password is required';
    return null;
  }

  Future<void> _onLoginPressed() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final response = await _authService.login(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      await _tokenStorage.saveToken(response.token);
      if (!mounted) return;
      _navigateAfterAuth(response);
    } on AuthException catch (e) {
      if (!mounted) return;
      // Always the backend's generic "Invalid email or password" — never
      // reveal whether the email is registered.
      setState(() => _errorMessage = e.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _onGoogleSignInPressed() => _runGoogleSignIn(_googleAuthService.signIn);

  /// Only the screen on top reacts — Signup can sit above Login in the stack,
  /// and both hear the same Google button events.
  bool get _isTopScreen => ModalRoute.of(context)?.isCurrent ?? true;

  void _onGoogleWebIdToken(String idToken) {
    if (!mounted || !_isTopScreen || _isLoading || _isGoogleLoading) return;
    _runGoogleSignIn(() async => idToken);
  }

  void _onGoogleWebError() {
    if (!mounted || !_isTopScreen) return;
    setState(() => _errorMessage = 'Google sign-in failed. Please try again.');
  }

  Future<void> _runGoogleSignIn(Future<String?> Function() getIdToken) async {
    setState(() {
      _isGoogleLoading = true;
      _errorMessage = null;
    });
    try {
      final idToken = await getIdToken();
      if (idToken == null) return; // user cancelled — not an error

      final response = await _authService.googleSignIn(idToken: idToken);
      await _tokenStorage.saveToken(response.token);
      if (!mounted) return;
      _navigateAfterAuth(response);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } finally {
      if (mounted) setState(() => _isGoogleLoading = false);
    }
  }

  void _navigateAfterAuth(AuthResponse response) {
    if (response.isSetupComplete) {
      // Home is about to become the navigator root — the floating NutriBot
      // bubble is post-auth only.
      chatBubbleVisible.value = true;
      Navigator.of(context).pushAndRemoveUntil(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 350),
          pageBuilder: (_, animation, __) =>
              HomeScreen(
                userService: _userService,
                tokenStorage: _tokenStorage,
                mealService: _mealService,
              ),
          transitionsBuilder: (_, animation, __, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
        (route) => false,
      );
    } else {
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 350),
          pageBuilder: (_, animation, __) => UserSetupScreen(
            userService: _userService,
            tokenStorage: _tokenStorage,
            mealService: _mealService,
          ),
          transitionsBuilder: (_, animation, __, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      );
    }
  }

  void _goToForgotPassword() {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, animation, __) => const ForgotPasswordScreen(),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  void _goToSignup() {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, animation, __) => const SignupScreen(),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('NutriX', style: AppTextStyles.logo),
                const SizedBox(height: 20),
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
                    child: Icon(Icons.eco_rounded, color: AppColors.primary, size: 56),
                  ),
                ),
                const SizedBox(height: 24),
                Text('Welcome Back', style: AppTextStyles.headingOf(context)),
                const SizedBox(height: 8),
                Text(
                  'Sign in to continue your health journey',
                  style: AppTextStyles.bodyOf(context),
                ),
                const SizedBox(height: 24),
                AuthErrorBanner(message: _errorMessage),
                AppTextField(
                  label: 'Email',
                  hint: 'name@example.com',
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  validator: _validateEmail,
                ),
                const SizedBox(height: 16),
                AppTextField(
                  label: 'Password',
                  hint: 'Enter your password',
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.done,
                  validator: _validatePassword,
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: AppColors.textMutedOf(context),
                      size: 20,
                    ),
                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _goToForgotPassword,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      'Forgot Password?',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: (_isLoading || _isGoogleLoading) ? null : _onLoginPressed,
                  child: LoadingButtonChild(
                    isLoading: _isLoading,
                    child: const Text('Login'),
                  ),
                ),
                const SizedBox(height: 24),
                SocialAuthRow(
                  onGooglePressed: _onGoogleSignInPressed,
                  isLoading: _isGoogleLoading,
                  isDisabled: _isLoading,
                  webButton: _googleAuthService.webButton(
                    dark: Theme.of(context).brightness == Brightness.dark,
                    signup: false,
                  ),
                ),
                const SizedBox(height: 24),
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    Text("Don't have an account? ", style: AppTextStyles.bodyOf(context)),
                    GestureDetector(
                      onTap: _goToSignup,
                      child: const Text(
                        'Sign up',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
