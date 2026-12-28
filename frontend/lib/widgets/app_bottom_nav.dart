import 'package:flutter/material.dart';
import '../navigation/route_names.dart';
import '../theme/app_colors.dart';

enum AppTab { home, history, exercise, profile }

/// The bottom nav bar content (without the FAB — that must live on the
/// same Scaffold as this via `floatingActionButton` +
/// `floatingActionButtonLocation: centerDocked` for the notch to align).
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.current,
    required this.onHomeTap,
    required this.onHistoryTap,
    required this.onExerciseTap,
    required this.onProfileTap,
  });

  final AppTab current;
  final VoidCallback onHomeTap;
  final VoidCallback onHistoryTap;
  final VoidCallback onExerciseTap;
  final VoidCallback onProfileTap;

  @override
  Widget build(BuildContext context) {
    return _NavPresence(child: _bar(context));
  }

  Widget _bar(BuildContext context) {
    return BottomAppBar(
      shape: const CircularNotchedRectangle(),
      notchMargin: 8,
      color: AppColors.cardOf(context),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      // Each item gets an equal share of the width (and shrinks to fit), so
      // the bar never overflows on a narrow phone or browser window.
      child: Row(
        children: [
          Expanded(
            child: _NavItem(
              icon: Icons.home_rounded,
              label: 'Home',
              selected: current == AppTab.home,
              onTap: onHomeTap,
            ),
          ),
          Expanded(
            child: _NavItem(
              icon: Icons.history_rounded,
              label: 'History',
              selected: current == AppTab.history,
              onTap: onHistoryTap,
            ),
          ),
          // Room for the centre "+" button's notch.
          const SizedBox(width: 64),
          Expanded(
            child: _NavItem(
              icon: Icons.fitness_center_rounded,
              label: 'Exercise',
              selected: current == AppTab.exercise,
              onTap: onExerciseTap,
            ),
          ),
          Expanded(
            child: _NavItem(
              icon: Icons.person_outline_rounded,
              label: 'Profile',
              selected: current == AppTab.profile,
              onTap: onProfileTap,
            ),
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
      key: Key('nav-$label'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      // No grey shade on the icons: after a tab is tapped the new screen opens
      // under the mouse, and the hover/press highlight stayed on the icon.
      // A keyboard focus ring is kept so Tab still shows where you are.
      splashFactory: NoSplash.splashFactory,
      overlayColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused) && !states.contains(WidgetState.hovered)
            ? color.withValues(alpha: 0.12)
            : Colors.transparent,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tells [bottomNavOnScreen] whether this bar's screen is the one on top.
/// A screen pushed over it (Manual Log, a dialog, a sheet) makes its route
/// no longer current, so the flag goes false until the user comes back.
class _NavPresence extends StatefulWidget {
  const _NavPresence({required this.child});
  final Widget child;

  @override
  State<_NavPresence> createState() => _NavPresenceState();
}

class _NavPresenceState extends State<_NavPresence> {
  static final Set<_NavPresenceState> _current = {};

  static void _publish() {
    // After the frame: the flag rebuilds the bubble, which must not happen
    // in the middle of this build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      bottomNavOnScreen.value = _current.isNotEmpty;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isCurrent = ModalRoute.isCurrentOf(context) ?? true;
    final changed = isCurrent ? _current.add(this) : _current.remove(this);
    if (changed) _publish();
  }

  @override
  void dispose() {
    if (_current.remove(this)) _publish();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
