import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/notification_settings.dart';
import '../providers/reminders_provider.dart';
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../widgets/settings_row.dart';
import '../widgets/squash_switch.dart';
import 'reminders_screen.dart';

const notificationSettingsFailedMessage =
    "Couldn't save your notification settings. Check your internet and try again.";
const notificationSettingsBlockedMessage =
    'Saved, but notifications are off for NutriX. Turn them on in your phone settings.';

/// Profile -> Notifications summary line.
String notificationSettingsSummary(NotificationSettings settings) {
  if (!settings.enabled) return 'Paused';
  final off = [
    if (!settings.mealReminders) 'meal reminders',
    if (!settings.workoutReminders) 'workout reminders',
    if (!settings.birthdayWish) 'birthday wish',
  ];
  if (off.isEmpty) return 'On';
  final list = off.length == 1 ? off.first : '${off.sublist(0, off.length - 1).join(', ')} and ${off.last}';
  return '${list[0].toUpperCase()}${list.substring(1)} off';
}

/// Profile -> Notifications: a master switch plus meal reminders and the
/// birthday wish, saved on the account. Turning a switch off only pauses —
/// each meal reminder keeps its own on/off and time.
class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key, this.mealService, this.tokenStorage});

  /// Forwarded to Reminders (and from there to History).
  final MealService? mealService;
  final TokenStorage? tokenStorage;

  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  @override
  void initState() {
    super.initState();
    // Normally already loaded from Home; fetch here if it wasn't.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<RemindersProvider>().ensureLoaded();
    });
  }

  Future<void> _change(Future<ReminderSaveResult> change) async {
    final result = await change;
    if (!mounted || result == ReminderSaveResult.saved) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            result == ReminderSaveResult.failed
                ? notificationSettingsFailedMessage
                : notificationSettingsBlockedMessage,
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final reminders = context.watch<RemindersProvider>();
    final settings = reminders.settings;
    // Until the saved switches are known, don't let the user flip the
    // defaults by mistake.
    final ready = reminders.loadError == null && !reminders.isLoading;
    final onCount = reminders.reminders.where((r) => r.enabled && !r.isWorkout).length;
    final workoutOn = reminders.reminders.any((r) => r.enabled && r.isWorkout);

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.arrow_back_rounded, color: AppColors.accentOf(context)),
                  ),
                  Expanded(
                    child: Text(
                      'Notifications',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.accentOf(context)),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Choose which notifications NutriX shows on this phone. Your choices are saved on your account.',
                style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondaryOf(context)),
              ),
              const SizedBox(height: 16),
              if (reminders.loadError != null)
                _LoadError(message: reminders.loadError!, onRetry: reminders.load)
              else if (reminders.isLoading)
                const Padding(padding: EdgeInsets.only(bottom: 12), child: LinearProgressIndicator()),
              _Card(
                children: [
                  SettingsRow(
                    key: const Key('notifications-master'),
                    icon: Icons.notifications_active_outlined,
                    title: 'Allow notifications',
                    subtitle: settings.enabled ? 'NutriX can send you notifications' : 'All notifications are paused',
                    trailing: SquashSwitch(
                      value: settings.enabled,
                      onChanged: ready ? (v) => _change(reminders.updateSettings(enabled: v)) : null,
                    ),
                  ),
                ],
              ),
              if (!settings.enabled) ...[
                const SizedBox(height: 10),
                Text(
                  'Paused. Your reminders and their times are kept, and come back when you turn notifications on.',
                  style: TextStyle(fontSize: 13, height: 1.4, color: AppColors.textSecondaryOf(context)),
                ),
              ],
              const SizedBox(height: 16),
              Opacity(
                opacity: settings.enabled ? 1 : 0.5,
                child: _Card(
                  children: [
                    SettingsRow(
                      key: const Key('notifications-meals'),
                      icon: Icons.restaurant_rounded,
                      title: 'Meal reminders',
                      subtitle: onCount == 0
                          ? 'No reminders turned on yet'
                          : '$onCount reminder${onCount == 1 ? '' : 's'} turned on',
                      trailing: SquashSwitch(
                        value: settings.mealReminders,
                        onChanged: ready && settings.enabled
                            ? (v) => _change(reminders.updateSettings(mealReminders: v))
                            : null,
                      ),
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    SettingsRow(
                      key: const Key('notifications-workout'),
                      icon: Icons.fitness_center_rounded,
                      title: 'Workout reminders',
                      subtitle: workoutOn ? 'A daily nudge to exercise' : 'No workout reminder turned on yet',
                      trailing: SquashSwitch(
                        value: settings.workoutReminders,
                        onChanged: ready && settings.enabled
                            ? (v) => _change(reminders.updateSettings(workoutReminders: v))
                            : null,
                      ),
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    SettingsRow(
                      key: const Key('notifications-birthday'),
                      icon: Icons.cake_outlined,
                      title: 'Birthday wish',
                      subtitle: 'A note from NutriX on your birthday',
                      trailing: SquashSwitch(
                        value: settings.birthdayWish,
                        onChanged: ready && settings.enabled
                            ? (v) => _change(reminders.updateSettings(birthdayWish: v))
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _Card(
                children: [
                  SettingsRow(
                    key: const Key('manage-reminders-row'),
                    icon: Icons.schedule_rounded,
                    title: 'Manage reminders',
                    subtitle: 'Times, add or remove reminders',
                    trailing: const SettingsChevron(),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            RemindersScreen(mealService: widget.mealService, tokenStorage: widget.tokenStorage),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.cardOf(context),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Column(children: children),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded, color: AppColors.error, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Settings not loaded. $message',
              style: TextStyle(fontSize: 13, color: AppColors.textPrimaryOf(context)),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
