import 'dart:async';

import 'package:flutter/material.dart';

import '../navigation/route_names.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../services/user_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/nutrix_logo.dart';
import 'home_screen.dart';
import 'onboarding_screen.dart';
import 'user_setup_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.userService, this.tokenStorage, this.mealService});

  /// Injectable for tests — defaults to real [UserService]/
  /// [SecureTokenStorage]/[MealService] in production.
  final UserService? userService;
  final TokenStorage? tokenStorage;
  final MealService? mealService;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const _splashDuration = Duration(seconds: 2);

  late final AnimationController _controller;
  late final Animation<double> _logoOpacity;
  late final Animation<double> _logoScale;
  late final Animation<double> _titleOpacity;
  late final Animation<double> _footerOpacity;
  late final Animation<double> _progress;

  Timer? _navigationTimer;

  late final UserService _userService = widget.userService ?? UserService();
  late final TokenStorage _tokenStorage = widget.tokenStorage ?? SecureTokenStorage();
  late final MealService _mealService = widget.mealService ?? MealService();

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(vsync: this, duration: _splashDuration);

    _logoOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.35, curve: Curves.easeOut),
    );
    _logoScale = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.4, curve: Curves.easeOutBack),
      ),
    );
    _titleOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.25, 0.55, curve: Curves.easeOut),
    );
    _footerOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.45, 0.7, curve: Curves.easeOut),
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.1, 1.0, curve: Curves.easeInOut),
    );

    _controller.forward();

    _navigationTimer = Timer(_splashDuration, _decideNextScreen);
  }

  /// No token -> Onboarding (never logged in, or already signed out).
  /// Token present -> ask the backend to confirm it's still valid and get
  /// the user's current setup state in the same call:
  ///   - 401 (definitely invalid/expired) -> wipe it, Onboarding.
  ///   - any other failure (network down, server error, timeout) -> leave
  ///     the token alone (it might still be fine) and fall back to
  ///     Onboarding rather than guessing where to route.
  ///   - success, isSetupComplete false -> resume at User Setup.
  ///   - success, isSetupComplete true -> Home.
  Future<void> _decideNextScreen() async {
    final token = await _tokenStorage.readToken();
    if (!mounted) return;

    if (token == null) {
      chatBubbleVisible.value = false;
      _goTo(const OnboardingScreen());
      return;
    }

    try {
      final profile = await _userService.getMe(token: token);
      if (!mounted) return;
      // The floating NutriBot bubble is post-auth only.
      chatBubbleVisible.value = profile.isSetupComplete;
      _goTo(
        profile.isSetupComplete
            ? HomeScreen(
                userService: _userService,
                tokenStorage: _tokenStorage,
                mealService: _mealService,
              )
            : UserSetupScreen(
                userService: _userService,
                tokenStorage: _tokenStorage,
                mealService: _mealService,
              ),
      );
    } on AuthException catch (e) {
      if (e.statusCode == 401) {
        await _tokenStorage.deleteToken();
      }
      if (!mounted) return;
      chatBubbleVisible.value = false;
      _goTo(const OnboardingScreen());
    }
  }

  void _goTo(Widget screen) {
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, animation, __) => screen,
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return Column(
              children: [
                const Spacer(flex: 3),
                FadeTransition(
                  opacity: _logoOpacity,
                  child: ScaleTransition(
                    scale: _logoScale,
                    child: const NutrixLogo(),
                  ),
                ),
                const SizedBox(height: 28),
                FadeTransition(
                  opacity: _titleOpacity,
                  child: Column(
                    children: [
                      const Text('NutriX', style: AppTextStyles.logo),
                      const SizedBox(height: 6),
                      Text(
                        'AI NUTRITION ANALYZER',
                        style: AppTextStyles.taglineOf(context),
                      ),
                    ],
                  ),
                ),
                const Spacer(flex: 4),
                FadeTransition(
                  opacity: _footerOpacity,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 64),
                    child: Column(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: _progress.value,
                            minHeight: 4,
                            backgroundColor: AppColors.borderOf(context),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Ready for your journey',
                          style: AppTextStyles.bodyOf(context),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 48),
              ],
            );
          },
        ),
      ),
    );
  }
}
