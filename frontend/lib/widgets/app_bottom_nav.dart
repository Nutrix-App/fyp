import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// The bottom nav bar content (without the FAB — that must live on the
/// same Scaffold as this via `floatingActionButton` +
/// `floatingActionButtonLocation: centerDocked` for the notch to align).
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.onHistoryTap,
    required this.onNutriBotTap,
    required this.onProfileTap,
  });

  final VoidCallback onHistoryTap;
  final VoidCallback onNutriBotTap;
  final VoidCallback onProfileTap;

  @override
  Widget build(BuildContext context) {
    return BottomAppBar(
      shape: const CircularNotchedRectangle(),
      notchMargin: 8,
      color: AppColors.background,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _NavItem(icon: Icons.home_rounded, label: 'Home', selected: true, onTap: () {}),
          _NavItem(
            icon: Icons.history_rounded,
            label: 'History',
            selected: false,
            onTap: onHistoryTap,
          ),
          const SizedBox(width: 40),
          _NavItem(
            icon: Icons.smart_toy_outlined,
            label: 'NutriBot',
            selected: false,
            onTap: onNutriBotTap,
          ),
          _NavItem(
            icon: Icons.person_outline_rounded,
            label: 'Profile',
            selected: false,
            onTap: onProfileTap,
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primary : AppColors.textMuted;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
