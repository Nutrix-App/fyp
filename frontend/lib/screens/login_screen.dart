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
import '../widgets/auth_backdrop.dart';
import '../widgets/auth_error_banner.dart';
import '../widgets/loading_button_child.dart';
import '../widgets/social_auth_row.dart';
import '../widgets/terms_agreement.dart';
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

  @override
  void dispose() {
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

  Future<void> _onGoogleSignInPressed() async {
    setState(() {
      _isGoogleLoading = true;
      _errorMessage = null;
    });
    try {
      final credential = await _googleAuthService.signIn();
      if (credential == null) return; // user cancelled — not an error

      final response = await _authService.googleSignIn(
        idToken: credential.idToken,
        accessToken: credential.accessToken,
      );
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
      // Setup becomes the only screen: Back on its first step must not
      // return to Signup/Login (the account already exists).
      Navigator.of(context).pushAndRemoveUntil(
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
        (route) => false,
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
      body: AuthBackdrop(
        child: SafeArea(
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  child: Column(
                    children: [
                      // Logo + card sit in the middle of the space above the
                      // bottom link (the spacers shrink to nothing on a short
                      // screen, which then scrolls).
                      const Spacer(),
                      const AuthRise(child: AuthLogo()),
                      const SizedBox(height: 18),
                      AuthRise(
                        delay: const Duration(milliseconds: 80),
                        child: AuthCard(child: _form(context)),
                      ),
                      const Spacer(),
                      const SizedBox(height: 20),
                      Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          Text("Don't have an account? ", style: AppTextStyles.bodyOf(context)),
                          GestureDetector(
                            onTap: _goToSignup,
                            child: Text(
                              'Sign up',
                              style: TextStyle(
                                color: AppColors.accentOf(context),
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _form(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Welcome Back', style: AppTextStyles.headingOf(context)),
          const SizedBox(height: 6),
          Text(
            'Sign in to continue your health journey',
            style: AppTextStyles.bodyOf(context),
          ),
          const SizedBox(height: 22),
          AuthErrorBanner(message: _errorMessage),
          AppTextField(
            label: 'Email',
            hint: 'name@example.com',
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            validator: _validateEmail,
            prefixIcon: Icons.mail_outline_rounded,
            bordered: true,
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: 'Password',
            hint: 'Enter your password',
            controller: _passwordController,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.done,
            validator: _validatePassword,
            prefixIcon: Icons.lock_outline_rounded,
            bordered: true,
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
              style: TextButton.styleFrom(overlayColor: Colors.transparent, 
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'Forgot Password?',
                style: TextStyle(
                  color: AppColors.accentOf(context),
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
          const SizedBox(height: 18),
          SocialAuthRow(
            label: 'Sign in with Google',
            onGooglePressed: _onGoogleSignInPressed,
            isLoading: _isGoogleLoading,
            isDisabled: _isLoading,
          ),
          const SizedBox(height: 12),
          const SizedBox(width: double.infinity, child: TermsNotice()),
        ],
      ),
    );
  }
}
