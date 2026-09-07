import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

enum AppTab { home, history, insights, profile }

/// The bottom nav bar content (without the FAB — that must live on the
/// same Scaffold as this via `floatingActionButton` +
/// `floatingActionButtonLocation: centerDocked` for the notch to align).
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.current,
    required this.onHomeTap,
    required this.onHistoryTap,
    required this.onInsightsTap,
    required this.onProfileTap,
  });

  final AppTab current;
  final VoidCallback onHomeTap;
  final VoidCallback onHistoryTap;
  final VoidCallback onInsightsTap;
  final VoidCallback onProfileTap;

  @override
  Widget build(BuildContext context) {
    return BottomAppBar(
      shape: const CircularNotchedRectangle(),
      notchMargin: 8,
      color: AppColors.cardOf(context),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _NavItem(
            icon: Icons.home_rounded,
            label: 'Home',
            selected: current == AppTab.home,
            onTap: onHomeTap,
          ),
          _NavItem(
            icon: Icons.history_rounded,
            label: 'History',
            selected: current == AppTab.history,
            onTap: onHistoryTap,
          ),
          const SizedBox(width: 40),
          _NavItem(
            icon: Icons.lightbulb_outline_rounded,
            label: 'Insights',
            selected: current == AppTab.insights,
            onTap: onInsightsTap,
          ),
          _NavItem(
            icon: Icons.person_outline_rounded,
            label: 'Profile',
            selected: current == AppTab.profile,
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
    final color = selected ? AppColors.accentOf(context) : AppColors.textMutedOf(context);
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
