import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/onboarding_page.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/brand_motion.dart';
import '../widgets/dots_indicator.dart';
import '../widgets/onboarding_animations.dart';
import 'signup_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pageController = PageController();
  int _currentPage = 0;

  static final _pages = <OnboardingPage>[
    OnboardingPage(
      title: 'Scan Your Food with AI',
      subtitle: 'Instantly know the calories and macros of your local cuisine with a single snap.',
      illustrationBuilder: (context) => const OnboardingCard(child: ScanAnimation()),
    ),
    OnboardingPage(
      title: 'Your AI Dietitian',
      subtitle: 'Chat with NutriBot anytime to log a meal by typing it, check your progress, or look up calories.',
      illustrationBuilder: (context) => const OnboardingCard(child: ChatAnimation()),
    ),
    OnboardingPage(
      title: 'Goals That Fit You',
      subtitle: 'Calorie and macro targets made from your own stats, plus a 30-day home workout plan.',
      illustrationBuilder: (context) => const OnboardingCard(child: GoalsAnimation()),
    ),
  ];

  bool get _isLastPage => _currentPage == _pages.length - 1;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onNext() {
    if (_isLastPage) {
      _goToSignup();
      return;
    }
    _pageController.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
  }

  void _onSkip() {
    if (_isLastPage) return;
    _pageController.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
  }

  void _goToSignup() {
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, animation, __) => const SignupScreen(),
        transitionsBuilder: (_, animation, __, child) => FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 16, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: NutrixWordmark(),
                    ),
                  ),
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: _isLastPage ? 0 : 1,
                    child: IgnorePointer(
                      ignoring: _isLastPage,
                      child: TextButton(
                        onPressed: _onSkip,
                        child: Text(
                          'Skip',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondaryOf(context),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: _pages.length,
                onPageChanged: (index) => setState(() => _currentPage = index),
                itemBuilder: (context, index) {
                  final page = _pages[index];
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      // The picture card keeps its shape and leaves room for the words.
                      const textRoom = 200.0;
                      // On a short screen the card gets smaller (at least 160 wide).
                      final byHeight = (constraints.maxHeight - textRoom).clamp(183.0, 392.0) * 342 / 392;
                      final cardWidth = math.max(160.0, math.min(constraints.maxWidth - 48, byHeight));
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Center(
                              child: SizedBox(width: cardWidth, child: page.illustrationBuilder(context)),
                            ),
                            const SizedBox(height: 28),
                            Text(
                              page.title,
                              style: AppTextStyles.headingOf(
                                context,
                              ).copyWith(fontSize: 28, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              page.subtitle,
                              style: AppTextStyles.bodyOf(context).copyWith(fontSize: 15.5, height: 1.5),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            DotsIndicator(count: _pages.length, activeIndex: _currentPage),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              child: ElevatedButton(
                onPressed: _onNext,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(_isLastPage ? 'Get Started' : 'Next'),
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward_rounded, size: 20),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
