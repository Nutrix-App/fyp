import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../navigation/route_names.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../services/user_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/brand_motion.dart';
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

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  static const _splashDuration = Duration(seconds: 2);

  /// The entrance: the logo fades in, then the name and tagline rise in.
  late final AnimationController _controller;

  /// The slow looping motion (the rings breathing, the loading bar),
  /// read as seconds since the screen opened. It runs for a while and then
  /// stops, so it never keeps the phone busy.
  late final AnimationController _loop;
  static const _loopSeconds = 24.0;

  Timer? _navigationTimer;

  late final UserService _userService = widget.userService ?? UserService();
  late final TokenStorage _tokenStorage = widget.tokenStorage ?? SecureTokenStorage();
  late final MealService _mealService = widget.mealService ?? MealService();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
    _loop = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (_loopSeconds * 1000).round()),
    );
    _navigationTimer = Timer(_splashDuration, _decideNextScreen);
  }

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (motionAllowed(context)) {
      _controller.forward();
      _loop.forward();
    } else {
      _controller.value = 1; // everything in its finished place
    }
  }

  /// No token -> Onboarding (never logged in, or already signed out).
  /// Token present -> ask the backend to confirm it's still valid and get
  /// the user's current setup state in the same call:
  ///   - 401 (definitely invalid/expired) -> wipe it, Onboarding.
  ///   - any other failure (network down, server error, timeout) -> leave
  ///     the token alone (it might still be fine) and stay here with a
  ///     "couldn't reach NutriX" message and a Try again button. Sending a
  ///     logged-in user to Onboarding made it look like they had been
  ///     logged out whenever the server was slow to wake up.
  ///   - success, isSetupComplete false -> resume at User Setup.
  ///   - success, isSetupComplete true -> Home.
  /// Set when the backend couldn't be reached with a saved token.
  String? _connectionError;
  bool _retrying = false;

  Future<void> _retry() async {
    setState(() => _retrying = true);
    await _decideNextScreen();
    if (mounted) setState(() => _retrying = false);
  }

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
            ? HomeScreen(userService: _userService, tokenStorage: _tokenStorage, mealService: _mealService)
            : UserSetupScreen(
                userService: _userService,
                tokenStorage: _tokenStorage,
                mealService: _mealService,
                savedProfile: profile,
              ),
      );
    } on AuthException catch (e) {
      if (e.statusCode == 401) {
        await _tokenStorage.deleteToken();
        if (!mounted) return;
        chatBubbleVisible.value = false;
        _goTo(const OnboardingScreen());
        return;
      }
      if (!mounted) return;
      setState(() => _connectionError = "We couldn't reach NutriX. Check your internet connection and try again.");
    }
  }

  void _goTo(Widget screen) {
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, animation, __) => screen,
        transitionsBuilder: (_, animation, __, child) => FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    _controller.dispose();
    _loop.dispose();
    super.dispose();
  }

  /// [from]..[to] of the entrance, eased.
  double _phase(double from, double to, {Curve curve = Curves.easeOut}) =>
      curve.transform(((_controller.value - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.accentOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      body: AnimatedBuilder(
        animation: Listenable.merge([_controller, _loop]),
        builder: (context, _) {
          final t = _loop.value * _loopSeconds; // seconds
          // 0..1..0, slowly (one breath every [period] seconds).
          double breath(double period, [double shift = 0]) => 0.5 - 0.5 * math.cos((t / period + shift) * 2 * math.pi);
          final logoIn = _phase(0.0, 0.6, curve: Curves.easeOutCubic);
          final nameIn = _phase(0.3, 0.8, curve: Curves.easeOutCubic);
          final taglineIn = _phase(0.45, 0.95, curve: Curves.easeOutCubic);
          final footerIn = _phase(0.6, 1.0);
          return Stack(
            fit: StackFit.expand,
            children: [
              // A soft green glow behind the logo, in the middle of the screen.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.12),
                    radius: 0.85,
                    colors: [
                      accent.withValues(alpha: dark ? 0.16 : 0.11),
                      accent.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
              SafeArea(
                child: Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 230,
                              height: 230,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  // Two soft rings that breathe very slowly.
                                  Transform.scale(
                                    scale: 0.95 + 0.05 * breath(7),
                                    child: _Circle(size: 230, color: accent.withValues(alpha: dark ? 0.08 : 0.06)),
                                  ),
                                  Transform.scale(
                                    scale: 0.96 + 0.04 * breath(7, 0.5),
                                    child: _Circle(size: 180, color: accent.withValues(alpha: dark ? 0.12 : 0.09)),
                                  ),
                                  Opacity(
                                    opacity: logoIn,
                                    child: Transform.scale(
                                      scale: 0.86 + 0.14 * logoIn,
                                      child: Container(
                                        width: 132,
                                        height: 132,
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: kBrandGreen.withValues(alpha: 0.18),
                                              blurRadius: 32,
                                              offset: const Offset(0, 12),
                                            ),
                                          ],
                                        ),
                                        alignment: Alignment.center,
                                        child: const LeafMark(size: 68),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 26),
                            _Rise(
                              progress: nameIn,
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: 'Nutri',
                                      style: TextStyle(color: accent),
                                    ),
                                    const TextSpan(
                                      text: 'X',
                                      style: TextStyle(color: kSaffron),
                                    ),
                                  ],
                                ),
                                textAlign: TextAlign.center,
                                style: wordmarkStyle(46),
                              ),
                            ),
                            const SizedBox(height: 6),
                            _Rise(
                              progress: taglineIn,
                              child: Text(
                                'AI NUTRITION ANALYZER',
                                textAlign: TextAlign.center,
                                style: AppTextStyles.taglineOf(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_connectionError != null)
                      _ConnectionError(message: _connectionError!, retrying: _retrying, onRetry: _retry)
                    else
                      Opacity(
                        opacity: footerIn,
                        child: Column(
                          children: [
                            _LoadingBar(progress: (t / 3) % 1, color: accent),
                            const SizedBox(height: 14),
                            Text(
                              'Made for Pakistani food',
                              textAlign: TextAlign.center,
                              style: AppTextStyles.bodyOf(context),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 48),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Shown instead of the loading bar when a logged-in user's session
/// couldn't be checked (no internet, or the server didn't answer).
class _ConnectionError extends StatelessWidget {
  const _ConnectionError({required this.message, required this.retrying, required this.onRetry});
  final String message;
  final bool retrying;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    key: const Key('splash-connection-error'),
    padding: const EdgeInsets.symmetric(horizontal: 32),
    child: Column(
      children: [
        Icon(Icons.wifi_off_rounded, color: AppColors.textMutedOf(context), size: 28),
        const SizedBox(height: 10),
        Text(message, textAlign: TextAlign.center, style: AppTextStyles.bodyOf(context)),
        const SizedBox(height: 16),
        SizedBox(
          width: 200,
          child: ElevatedButton(
            key: const Key('splash-retry'),
            onPressed: retrying ? null : onRetry,
            child: retrying
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
                : const Text('Try again'),
          ),
        ),
      ],
    ),
  );
}

/// Fades in while moving up a little ([progress] 0..1).
class _Rise extends StatelessWidget {
  const _Rise({required this.progress, required this.child});
  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: progress,
    child: Transform.translate(offset: Offset(0, 12 * (1 - progress)), child: child),
  );
}

class _Circle extends StatelessWidget {
  const _Circle({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// A short bar sweeping slowly across a track while the app starts.
class _LoadingBar extends StatelessWidget {
  const _LoadingBar({required this.progress, required this.color});
  final double progress; // 0..1 of one sweep
  final Color color;

  @override
  Widget build(BuildContext context) {
    const width = 120.0;
    const bar = 44.0;
    final x = -bar + (width + bar) * Curves.easeInOut.transform(progress);
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: Container(
        width: width,
        height: 5,
        color: AppColors.borderOf(context),
        child: Stack(
          children: [
            Positioned(
              left: x,
              top: 0,
              bottom: 0,
              child: Container(
                width: bar,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
