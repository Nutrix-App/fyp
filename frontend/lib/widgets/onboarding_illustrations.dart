import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Icon-based stand-ins for the Onboarding illustrations — the Figma mock
/// uses photographic assets (avocado scan, plated meal) that aren't
/// available as exported files. Once real photography/illustration assets
/// exist, drop them in assets/images/ and swap the `child` of
/// _IllustrationCard for an Image.asset here.
const double _cardSize = 260;

class _IllustrationCard extends StatelessWidget {
  const _IllustrationCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _cardSize,
      height: _cardSize,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primaryLight, Color(0xFFDCEEE4)],
        ),
      ),
      child: child,
    );
  }
}

class _FloatingBadge extends StatelessWidget {
  const _FloatingBadge({
    required this.label,
    required this.dotColor,
  });

  final String label;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Page 1 — "Scan Your Food with AI": a camera-viewfinder frame with
/// floating result badges.
class ScanIllustration extends StatelessWidget {
  const ScanIllustration({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _cardSize,
      height: _cardSize + 30,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          _IllustrationCard(
            child: Center(
              child: Container(
                width: _cardSize * 0.7,
                height: _cardSize * 0.7,
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.primary, width: 1.5),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  Icons.center_focus_strong_rounded,
                  color: AppColors.primary,
                  size: 56,
                ),
              ),
            ),
          ),
          const Positioned(
            top: 70,
            right: 4,
            child: _FloatingBadge(label: '160 kcal', dotColor: AppColors.primary),
          ),
          const Positioned(
            bottom: 70,
            left: 4,
            child: _FloatingBadge(label: 'Healthy Fats', dotColor: Color(0xFFDC2626)),
          ),
        ],
      ),
    );
  }
}

/// Page 2 — "Your AI Dietitian": a chat-bubble mockup with floating food
/// icon chips and badges.
class ChatIllustration extends StatelessWidget {
  const ChatIllustration({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _cardSize,
      height: _cardSize + 30,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          _IllustrationCard(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      _MiniIconChip(icon: Icons.eco_rounded, color: Color(0xFF12805C)),
                      SizedBox(width: 10),
                      _MiniIconChip(icon: Icons.apple, color: Color(0xFFDC2626)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.primaryDark,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Text(
                      "Hi, I'm NutriX. How can I help you eat healthier today?",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: -6,
            right: 8,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 10,
                  ),
                ],
              ),
              child: const Icon(Icons.chat_bubble_rounded, color: AppColors.primary, size: 20),
            ),
          ),
          const Positioned(
            bottom: 22,
            left: 4,
            child: _IconBadge(icon: Icons.restaurant_rounded),
          ),
        ],
      ),
    );
  }
}

class _MiniIconChip extends StatelessWidget {
  const _MiniIconChip({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: color, size: 16),
    );
  }
}

/// Page 3 — "Tailored Nutrition": a soft gradient card representing a
/// personalized meal plan.
class MealPlanIllustration extends StatelessWidget {
  const MealPlanIllustration({super.key});

  @override
  Widget build(BuildContext context) {
    return _IllustrationCard(
      child: Center(
        child: Container(
          width: 96,
          height: 96,
          decoration: const BoxDecoration(
            color: AppColors.background,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.restaurant_menu_rounded,
            color: AppColors.primary,
            size: 44,
          ),
        ),
      ),
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 10),
        ],
      ),
      child: Icon(icon, color: AppColors.textPrimary, size: 18),
    );
  }
}
