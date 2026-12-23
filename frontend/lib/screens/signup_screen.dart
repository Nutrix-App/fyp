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
import '../widgets/terms_agreement.dart';
import 'home_screen.dart';
import 'login_screen.dart';
import 'user_setup_screen.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({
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
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;
  bool _isGoogleLoading = false;

  /// "I agree to the Terms & Conditions and Privacy Policy" is ticked.
  bool _agreed = false;
  bool _showAgreeError = false;

  /// False (and shows the reminder) until the user ticks the agreement.
  bool _checkAgreed() {
    if (_agreed) return true;
    setState(() => _showAgreeError = true);
    return false;
  }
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
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String? _validateName(String? value) {
    if (value == null || value.trim().isEmpty) return 'Full name is required';
    return null;
  }

  String? _validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) return 'Email is required';
    if (!_emailRegex.hasMatch(value.trim())) return 'Enter a valid email address';
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return 'Password is required';
    if (value.length < 8) return 'Password must be at least 8 characters';
    return null;
  }

  String? _validateConfirmPassword(String? value) {
    if (value == null || value.isEmpty) return 'Please confirm your password';
    if (value != _passwordController.text) return 'Passwords do not match';
    return null;
  }

  Future<void> _onSignUpPressed() async {
    final formOk = _formKey.currentState!.validate();
    if (!_checkAgreed() || !formOk) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final response = await _authService.signup(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      await _tokenStorage.saveToken(response.token);
      if (!mounted) return;
      _navigateAfterAuth(response);
    } on AuthException catch (e) {
      if (!mounted) return;
      // e.g. "An account with this email already exists" — specific and
      // safe to show for signup, unlike login where email-existence must
      // stay hidden.
      setState(() => _errorMessage = e.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _onGoogleSignInPressed() async {
    if (!_checkAgreed()) return;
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

  /// Shared by the email/password and Google flows — Google sign-in from
  /// this screen can still land on an *existing* (already set-up) account,
  /// so it isn't safe to assume Setup like a fresh signup would be.
  void _navigateAfterAuth(AuthResponse response) {
    if (response.isSetupComplete) {
      // Home is about to become the navigator root — the floating NutriBot
      // bubble is post-auth only.
      chatBubbleVisible.value = true;
      Navigator.of(context).pushAndRemoveUntil(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 350),
          pageBuilder: (_, animation, __) => HomeScreen(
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

  void _goToLogin() {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, animation, __) => const LoginScreen(),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // On a phone-sized screen everything fits on one screen: no hero box and
    // a flat form, so "Sign up with Google" is visible without scrolling.
    // Taller windows get the hero box and the card. (It still scrolls on a
    // very small screen, so nothing overflows.)
    final compact = MediaQuery.sizeOf(context).height < 900;
    final gap = compact ? 8.0 : 16.0;
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, 16, 24, compact ? 8 : 24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('NutriX', style: AppTextStyles.logo),
                SizedBox(height: compact ? 8 : 20),
                // Phone-sized: the leaf from Login's hero box, small, so the
                // two screens look related without the hero box's height.
                if (compact) ...[
                  Center(
                    child: Container(
                      key: const Key('signup-leaf-badge'),
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [AppColors.primaryLight, Color(0xFFDCEEE4)],
                        ),
                      ),
                      child: const Center(
                        child: Icon(Icons.eco_rounded, color: AppColors.primary, size: 24),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (!compact) ...[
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
                ],
                Text('Create an Account', style: AppTextStyles.headingOf(context)),
                const SizedBox(height: 8),
                Text(
                  'Your personalized journey to vitality starts here.',
                  style: AppTextStyles.bodyOf(context),
                ),
                SizedBox(height: compact ? 8 : 24),
                AuthErrorBanner(message: _errorMessage),
                Container(
                  padding: compact ? EdgeInsets.zero : const EdgeInsets.all(20),
                  decoration: compact
                      ? null
                      : BoxDecoration(
                          color: AppColors.cardOf(context),
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.06),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                  child: Column(
                    children: [
                      AppTextField(
                        label: 'Full Name',
                        hint: 'John Doe',
                        controller: _nameController,
                        keyboardType: TextInputType.name,
                        textInputAction: TextInputAction.next,
                        validator: _validateName,
                      ),
                      SizedBox(height: gap),
                      AppTextField(
                        label: 'Email',
                        hint: 'email@nutrix.com',
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        validator: _validateEmail,
                      ),
                      SizedBox(height: gap),
                      AppTextField(
                        label: 'Password',
                        hint: 'At least 8 characters',
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        textInputAction: TextInputAction.next,
                        validator: _validatePassword,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: AppColors.textMutedOf(context),
                            size: 20,
                          ),
                          onPressed: () =>
                              setState(() => _obscurePassword = !_obscurePassword),
                        ),
                      ),
                      SizedBox(height: gap),
                      AppTextField(
                        label: 'Confirm Password',
                        hint: 'Re-enter your password',
                        controller: _confirmPasswordController,
                        obscureText: _obscureConfirmPassword,
                        textInputAction: TextInputAction.done,
                        validator: _validateConfirmPassword,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureConfirmPassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: AppColors.textMutedOf(context),
                            size: 20,
                          ),
                          onPressed: () => setState(
                            () => _obscureConfirmPassword = !_obscureConfirmPassword,
                          ),
                        ),
                      ),
                      SizedBox(height: compact ? 8 : 16),
                      TermsAgreement(
                        value: _agreed,
                        showError: _showAgreeError,
                        onChanged: (v) => setState(() {
                          _agreed = v;
                          if (v) _showAgreeError = false;
                        }),
                      ),
                      SizedBox(height: compact ? 8 : 16),
                      ElevatedButton(
                        onPressed: (_isLoading || _isGoogleLoading) ? null : _onSignUpPressed,
                        child: LoadingButtonChild(
                          isLoading: _isLoading,
                          child: const Text('SignUp'),
                        ),
                      ),
                      SizedBox(height: compact ? 12 : 24),
                      SocialAuthRow(
                        label: 'Sign up with Google',
                        onGooglePressed: _onGoogleSignInPressed,
                        isLoading: _isGoogleLoading,
                        isDisabled: _isLoading,
                      ),
                    ],
                  ),
                ),
                SizedBox(height: compact ? 8 : 20),
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    Text('Already have an account? ', style: AppTextStyles.bodyOf(context)),
                    GestureDetector(
                      onTap: _goToLogin,
                      child: const Text(
                        'Login',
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
