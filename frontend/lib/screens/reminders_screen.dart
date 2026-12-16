import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/meal_reminder.dart';
import '../models/notification_settings.dart';
import '../providers/profile_provider.dart';
import '../providers/reminders_provider.dart';
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/initials_avatar.dart';
import 'history_screen.dart';
import '../widgets/log_choice_sheet.dart';
import 'exercise_screen.dart';
import 'notification_settings_screen.dart';

const reminderSaveFailedMessage = "Couldn't save your reminder. Check your internet and try again.";
const notificationsBlockedMessage =
    'Reminder saved, but notifications are off for NutriX. Turn them on in your phone settings.';

/// Shows a SnackBar when a reminder change wasn't saved, or saved but the
/// phone blocks notifications.
Future<void> _reportSave(BuildContext context, Future<ReminderSaveResult> change) async {
  final result = await change;
  if (!context.mounted || result == ReminderSaveResult.saved) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(result == ReminderSaveResult.failed ? reminderSaveFailedMessage : notificationsBlockedMessage),
      ),
    );
}

class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key, this.mealService, this.tokenStorage});

  /// Forwarded to History (which eager-fetches on open), same reasoning
  /// as HomeScreen's own DI chain — not used by Reminders itself.
  final MealService? mealService;
  final TokenStorage? tokenStorage;

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  MealService? get mealService => widget.mealService;
  TokenStorage? get tokenStorage => widget.tokenStorage;

  @override
  void initState() {
    super.initState();
    // Normally already loaded from Home; fetch here if it wasn't.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<RemindersProvider>().ensureLoaded();
    });
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, animation, __) => screen,
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  Future<void> _openAddReminderSheet(BuildContext context) async {
    var selectedMealType = 'breakfast';
    var selectedTime = const TimeOfDay(hour: 8, minute: 0);

    final result = await showModalBottomSheet<(String, TimeOfDay)>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Add Reminder', style: AppTextStyles.headingOf(context)),
                    const SizedBox(height: 20),
                    Text(
                      'TYPE',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondaryOf(sheetContext),
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final mealType in kReminderTypeLabels.keys)
                          _MealTypeChip(
                            label: kReminderTypeLabels[mealType]!,
                            selected: selectedMealType == mealType,
                            onTap: () => setSheetState(() => selectedMealType = mealType),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'TIME',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondaryOf(sheetContext),
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                    InkWell(
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: sheetContext,
                          initialTime: selectedTime,
                        );
                        if (picked != null) setSheetState(() => selectedTime = picked);
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceOf(sheetContext),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.access_time_rounded,
                              color: AppColors.textSecondaryOf(sheetContext),
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              formatReminderTime(selectedTime.hour, selectedTime.minute),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimaryOf(sheetContext),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: () =>
                          Navigator.of(sheetContext).pop((selectedMealType, selectedTime)),
                      child: const Text('Add'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );

    if (result == null || !context.mounted) return;
    final (mealType, time) = result;
    await _reportSave(
      context,
      context.read<RemindersProvider>().add(mealType: mealType, hour: time.hour, minute: time.minute),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProfileProvider>();
    final profile = provider.profile;
    final reminders = context.watch<RemindersProvider>();

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: const LogChoiceFab(),
      bottomNavigationBar: AppBottomNav(
        current: AppTab.profile,
        onHomeTap: () => Navigator.of(context).popUntil((route) => route.isFirst),
        onHistoryTap: () => _push(
          context,
          HistoryScreen(mealService: mealService, tokenStorage: tokenStorage),
        ),
        onExerciseTap: () => _push(context, const ExerciseScreen()),
        onProfileTap: () => Navigator.of(context).pop(),
      ),
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimaryOf(context)),
                  ),
                  Expanded(
                    child: Text(
                      'Reminders',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimaryOf(context),
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    customBorder: const CircleBorder(),
                    child: InitialsAvatar(
                      name: profile.name,
                      photoBytes: provider.photoBytes,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'REMINDERS',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondaryOf(context),
                        letterSpacing: 0.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  InkWell(
                    onTap: () => _openAddReminderSheet(context),
                    borderRadius: BorderRadius.circular(8),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                      child: Row(
                        children: [
                          Icon(Icons.add_rounded, color: AppColors.primary, size: 18),
                          SizedBox(width: 2),
                          Text(
                            'Add Reminder',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (!reminders.settings.mealRemindersActive || !reminders.settings.workoutRemindersActive)
                _PausedCard(
                  message: _pausedMessage(reminders.settings),
                  onOpenSettings: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => NotificationSettingsScreen(mealService: mealService, tokenStorage: tokenStorage),
                    ),
                  ),
                ),
              if (reminders.loadError != null)
                _LoadErrorCard(message: reminders.loadError!, onRetry: reminders.load)
              else if (reminders.isLoading && reminders.reminders.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              for (final reminder in reminders.reminders) ...[
                Dismissible(
                  key: ValueKey(reminder.id),
                  direction: DismissDirection.endToStart,
                  confirmDismiss: (_) => showDialog<bool>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      title: const Text('Delete Reminder'),
                      content: Text('Remove the ${reminder.name} reminder at ${reminder.timeLabel}?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(dialogContext).pop(false),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(dialogContext).pop(true),
                          child: const Text('Delete', style: TextStyle(color: AppColors.error)),
                        ),
                      ],
                    ),
                  ).then((confirmed) => confirmed ?? false),
                  onDismissed: (_) => _reportSave(context, reminders.remove(reminder.id)),
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    decoration: BoxDecoration(
                      color: AppColors.error,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.cardOf(context),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Theme.of(context).brightness == Brightness.dark
                                ? AppColors.darkCardElevated
                                : AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(reminder.icon, color: AppColors.accentOf(context), size: 20),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                reminder.name,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimaryOf(context),
                                ),
                              ),
                              Text(
                                reminder.timeLabel,
                                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context)),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: reminder.enabled,
                          onChanged: (value) => _reportSave(context, reminders.setEnabled(reminder.id, value)),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.primaryDark,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Smart Tracking',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'NutriX AI learns your habits to optimize reminder times.',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white38, width: 1.5),
                      ),
                      child: const Icon(Icons.smart_toy_outlined, color: Colors.white, size: 26),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 64), // clears the FAB/nav bar
            ],
          ),
        ),
      ),
    );
  }
}

String _pausedMessage(NotificationSettings settings) {
  if (!settings.enabled) return 'All notifications are paused, so none of these will ring.';
  if (!settings.mealReminders && !settings.workoutReminders) {
    return 'Meal and workout reminders are turned off, so none of these will ring.';
  }
  return settings.mealReminders
      ? 'Workout reminders are turned off, so your workout reminder will not ring.'
      : 'Meal reminders are turned off, so your meal reminders will not ring.';
}

class _PausedCard extends StatelessWidget {
  const _PausedCard({required this.message, required this.onOpenSettings});

  final String message;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('reminders-paused'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.notifications_paused_outlined, color: AppColors.warning, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: TextStyle(fontSize: 13, color: AppColors.textPrimaryOf(context))),
          ),
          TextButton(onPressed: onOpenSettings, child: const Text('Settings')),
        ],
      ),
    );
  }
}

class _LoadErrorCard extends StatelessWidget {
  const _LoadErrorCard({required this.message, required this.onRetry});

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
              'Reminders not loaded. $message',
              style: TextStyle(fontSize: 13, color: AppColors.textPrimaryOf(context)),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _MealTypeChip extends StatelessWidget {
  const _MealTypeChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.accentOf(context) : AppColors.surfaceOf(context),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppColors.textPrimaryOf(context),
          ),
        ),
      ),
    );
  }
}
