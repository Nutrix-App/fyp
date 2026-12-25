import 'package:flutter/material.dart';

import '../screens/log_screen.dart';
import '../screens/manual_log_screen.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// The central bottom-nav "+" button. Tapping it opens a choice sheet
/// (scan a photo, or log a meal by hand) instead of jumping straight into
/// the camera. [mealType] — set when this was launched from a Home
/// "Today's Meals" card's "+" — is carried into whichever path is picked.
class LogChoiceFab extends StatelessWidget {
  const LogChoiceFab({super.key, this.mealType, this.tokenStorage});

  final String? mealType;

  /// Forwarded to Manual Log (its food search needs the login token).
  final TokenStorage? tokenStorage;

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton(
      onPressed: () => showLogChoiceSheet(
        context,
        mealType: mealType,
        tokenStorage: tokenStorage,
      ),
      backgroundColor: AppColors.primary,
      shape: const CircleBorder(),
      child: const Icon(Icons.add_rounded, color: Colors.white),
    );
  }
}

enum _LogChoice { scan, manual }

/// Bottom sheet with "Scan Food (Photo)" and "Log Manually". Same `showModalBottomSheet` shape/heading style as History's
/// filter sheet. Pushes the chosen screen, forwarding [mealType].
Future<void> showLogChoiceSheet(
  BuildContext context, {
  String? mealType,
  TokenStorage? tokenStorage,
}) async {
  final choice = await showModalBottomSheet<_LogChoice>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Add a meal', style: AppTextStyles.headingOf(context)),
            ),
          ),
          _ChoiceTile(
            icon: Icons.photo_camera_rounded,
            title: 'Scan Food (Photo)',
            subtitle: 'Take or pick a photo and let AI identify it',
            onTap: () => Navigator.pop(context, _LogChoice.scan),
          ),
          _ChoiceTile(
            icon: Icons.edit_rounded,
            title: 'Log Manually',
            subtitle: 'Search a dish and enter the amount yourself',
            onTap: () => Navigator.pop(context, _LogChoice.manual),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );

  if (choice == null || !context.mounted) return;

  switch (choice) {
    case _LogChoice.scan:
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => LogScreen(mealType: mealType)));
    case _LogChoice.manual:
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ManualLogScreen(mealType: mealType, tokenStorage: tokenStorage),
        ),
      );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: AppColors.accentOf(context).withValues(alpha: 0.12),
        child: Icon(icon, color: AppColors.accentOf(context)),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimaryOf(context),
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context)),
      ),
    );
  }
}
