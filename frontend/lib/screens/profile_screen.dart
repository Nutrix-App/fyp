import 'dart:async';

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../utils/camera_errors.dart';
import '../navigation/route_names.dart';
import '../providers/chat_provider.dart';
import '../providers/dashboard_provider.dart';
import '../providers/exercise_provider.dart';
import '../providers/history_provider.dart';
import '../providers/profile_provider.dart';
import '../providers/reminders_provider.dart';
import '../services/recent_foods.dart';
import 'photo_adjust_screen.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../services/user_service.dart';
import '../config/app_info.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/birthday.dart';
import '../utils/health_metrics.dart';
import '../utils/monthly_plan.dart';
import '../utils/units.dart';
import '../widgets/brand_motion.dart';
import '../widgets/theme_ink_transition.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/date_of_birth_picker.dart';
import '../widgets/initials_avatar.dart';
import '../widgets/settings_row.dart';
import '../widgets/units_sheet.dart';
import 'account_security_screen.dart';
import 'export_report_screen.dart';
import 'history_screen.dart';
import 'legal_document_screen.dart';
import '../widgets/log_choice_sheet.dart';
import '../widgets/squash_switch.dart';
import 'login_screen.dart';
import 'exercise_screen.dart';
import 'help_support_screen.dart';
import 'monthly_plan_screen.dart';
import 'notification_settings_screen.dart';
import 'reminders_screen.dart';
import 'signup_screen.dart';
import 'stats_edit_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    this.userService,
    this.tokenStorage,
    this.mealService,
    this.photoPicker,
    this.photoAdjuster,
    this.dateOfBirthPicker,
  });

  /// Injectable for tests — defaults to real [UserService]/
  /// [SecureTokenStorage] in production. Used by Sign Out (clearing the
  /// token), Delete Account (calling the backend + clearing), and
  /// forwarded on to History (which eager-fetches on open, same reasoning
  /// as HomeScreen's own DI chain).
  final UserService? userService;
  final TokenStorage? tokenStorage;
  final MealService? mealService;

  /// Picks a photo from the camera/gallery; tests pass a fake because
  /// image_picker needs a platform channel.
  final ProfilePhotoPicker? photoPicker;

  /// "Adjust photo" step after picking — injectable because the real screen
  /// needs the image codec, which widget tests only run inside runAsync.
  final ProfilePhotoAdjuster? photoAdjuster;

  /// Date-of-birth picker for the Birthday row; tests pass a fake.
  final DateOfBirthPicker? dateOfBirthPicker;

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

  /// Profile photo (camera badge): take/choose a photo, or remove it.
  /// Saved on the account (`PUT /api/users/me/photo`, MongoDB); the screen
  /// only shows the new photo once the backend has it.
  Future<void> _pickProfilePhoto(BuildContext context) async {
    final hasPhoto = context.read<ProfileProvider>().photoBytes != null;
    final choice = await showModalBottomSheet<_PhotoAction>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasPhoto)
              ListTile(
                leading: const Icon(Icons.crop_rounded),
                title: const Text('Adjust Photo'),
                onTap: () => Navigator.of(sheetContext).pop(_PhotoAction.adjust),
              ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take Photo'),
              onTap: () => Navigator.of(sheetContext).pop(_PhotoAction.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.of(sheetContext).pop(_PhotoAction.gallery),
            ),
            if (hasPhoto)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
                title: const Text('Remove Photo', style: TextStyle(color: AppColors.error)),
                onTap: () => Navigator.of(sheetContext).pop(_PhotoAction.remove),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;

    Uint8List? bytes;
    if (choice == _PhotoAction.adjust) {
      bytes = context.read<ProfileProvider>().photoBytes;
      if (bytes == null) return;
    } else if (choice != _PhotoAction.remove) {
      try {
        bytes = await (photoPicker ?? pickResizedPhoto)(
          choice == _PhotoAction.camera ? ImageSource.camera : ImageSource.gallery,
        );
      } catch (e) {
        if (context.mounted) _showSnack(context, cameraErrorMessage(e, gallery: choice != _PhotoAction.camera));
        return;
      }
      if (bytes == null || !context.mounted) return; // user cancelled
    }
    if (bytes != null) {
      // Let the user choose which part shows in the circle (move + zoom).
      bytes = await (photoAdjuster ?? adjustProfilePhoto)(context, bytes);
      if (bytes == null || !context.mounted) return; // cancelled
    }

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    final service = userService ?? UserService();
    try {
      final token = await (tokenStorage ?? SecureTokenStorage()).readToken();
      if (token == null) throw const AuthException('Please log in again.');
      if (bytes == null) {
        await service.deleteProfilePhoto(token: token);
      } else {
        await service.uploadProfilePhoto(token: token, bytes: bytes);
      }
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // close the spinner
      final profile = context.read<ProfileProvider>();
      if (bytes == null) {
        profile.clearProfilePhoto();
      } else {
        profile.setProfilePhoto(bytes);
      }
    } on AuthException catch (e) {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // close the spinner
      _showSnack(context, "Couldn't save your photo. ${e.message}");
    }
  }

  /// Birthday row: pick a date of birth and save it on the account
  /// (`PUT /api/users/birthday`). The age then follows the date by itself,
  /// and the yearly birthday wish is scheduled on this phone.
  Future<void> _editBirthday(BuildContext context) async {
    final current = context.read<ProfileProvider>().profile.dateOfBirth;
    final picked = await (dateOfBirthPicker ?? showDateOfBirthPicker)(context, current);
    if (picked == null || !context.mounted) return;
    final dob = dateOnly(picked);
    final error = dateOfBirthError(dob, DateTime.now());
    if (error != null) {
      _showSnack(context, error);
      return;
    }
    if (current != null && dateOnly(current) == dob) return; // unchanged

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final token = await (tokenStorage ?? SecureTokenStorage()).readToken();
      if (token == null) throw const AuthException('Please log in again.');
      final saved = await (userService ?? UserService()).updateBirthday(token: token, dateOfBirth: dob);
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // close the spinner
      context.read<ProfileProvider>().applyBackendProfile(saved);
      final notificationsAllowed = await context.read<RemindersProvider>().syncBirthday(
        dateOfBirth: saved.dateOfBirth,
        name: saved.name,
        askPermission: true,
      );
      if (!context.mounted) return;
      _showSnack(
        context,
        notificationsAllowed
            ? 'Birthday saved.'
            : 'Birthday saved, but notifications are off for NutriX, so the birthday wish won\'t show.',
      );
    } on AuthException catch (e) {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // close the spinner
      _showSnack(context, "Couldn't save your birthday. ${e.message}");
    }
  }

  /// Units row: height cm or ft/in, weight kg or lb (first picked in
  /// Setup). Saved on the account; the numbers stay in cm/kg.
  Future<void> _editUnits(BuildContext context) async {
    final profile = context.read<ProfileProvider>().profile;
    final picked = await showUnitsSheet(
      context,
      heightUnit: profile.heightUnit,
      weightUnit: profile.weightUnit,
    );
    if (picked == null || !context.mounted) return;
    final (heightUnit, weightUnit) = picked;
    if (heightUnit == profile.heightUnit && weightUnit == profile.weightUnit) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final token = await (tokenStorage ?? SecureTokenStorage()).readToken();
      if (token == null) throw const AuthException('Please log in again.');
      final saved = await (userService ?? UserService()).updateUnits(
        token: token,
        heightUnit: heightUnit,
        weightUnit: weightUnit,
      );
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // close the spinner
      context.read<ProfileProvider>().setUnits(heightUnit: saved.heightUnit, weightUnit: saved.weightUnit);
      _showSnack(context, 'Units saved.');
    } on AuthException catch (e) {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // close the spinner
      _showSnack(context, "Couldn't save your units. ${e.message}");
    }
  }

  void _showSnack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmDeleteAccount(BuildContext context) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete Account',
      message: 'This action is permanent and cannot be undone. Are you sure you want to delete your account?',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !context.mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    final storage = tokenStorage ?? SecureTokenStorage();
    try {
      final token = await storage.readToken();
      if (token == null) {
        throw const AuthException('Please log in again.');
      }

      await (userService ?? UserService()).deleteAccount(token: token);
      await storage.deleteToken();
      if (!context.mounted) return;

      Navigator.of(context, rootNavigator: true).pop(); // close the spinner
      context.read<ProfileProvider>().reset();
      context.read<DashboardProvider>().reset();
      context.read<HistoryProvider>().reset();
      context.read<ChatProvider>().reset();
      context.read<ExerciseProvider>().reset();
      unawaited(context.read<RemindersProvider>().reset());
      // The next person on this phone shouldn't see these Manual Log picks.
      unawaited(RecentFoods().clear());
      chatBubbleVisible.value = false;

      Navigator.of(context).pushAndRemoveUntil(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 350),
          pageBuilder: (_, animation, __) => const SignupScreen(),
          transitionsBuilder: (_, animation, __, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
        (route) => false,
      );
    } on AuthException catch (e) {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // close the spinner
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _confirmSignOut(BuildContext context) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Sign Out',
      message: 'Are you sure you want to sign out?',
      confirmLabel: 'Sign Out',
    );
    if (!confirmed || !context.mounted) return;

    await (tokenStorage ?? SecureTokenStorage()).deleteToken();
    if (!context.mounted) return;

    context.read<ChatProvider>().reset();
    context.read<ExerciseProvider>().reset();
    unawaited(context.read<RemindersProvider>().reset());
    unawaited(RecentFoods().clear());
    context.read<ProfileProvider>().forgetProfilePhoto();
    chatBubbleVisible.value = false;

    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, animation, __) => const LoginScreen(),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProfileProvider>();
    final notificationSettings = context.watch<RemindersProvider>().settings;
    final profile = provider.profile;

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
        onExerciseTap: () => _push(
          context,
          ExerciseScreen(mealService: mealService, tokenStorage: tokenStorage),
        ),
        onProfileTap: () {},
      ),
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const NutrixWordmark(),
                  InitialsAvatar(name: profile.name, photoBytes: provider.photoBytes),
                ],
              ),
              const SizedBox(height: 8),
              Center(
                child: Column(
                  children: [
                    Stack(
                      children: [
                        provider.photoBytes != null
                            ? CircleAvatar(
                                radius: 55,
                                backgroundImage: MemoryImage(provider.photoBytes!),
                              )
                            : InitialsAvatar(name: profile.name, size: 110),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: InkWell(
                            key: const Key('profile-photo-badge'),
                            onTap: () => _pickProfilePhoto(context),
                            customBorder: const CircleBorder(),
                            child: Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.scaffoldBg(context), width: 2),
                              ),
                              child: const Icon(
                                Icons.camera_alt_rounded,
                                color: Colors.white,
                                size: 16,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(profile.name, style: AppTextStyles.headingOf(context)),
                    const SizedBox(height: 2),
                    Text(profile.email, style: AppTextStyles.bodyOf(context)),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.cardOf(context),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Current Stats',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                        InkWell(
                          onTap: () => _push(
                            context,
                            StatsEditScreen(
                              mealService: mealService,
                              tokenStorage: tokenStorage,
                              userService: userService,
                            ),
                          ),
                          customBorder: const CircleBorder(),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(Icons.edit_rounded, color: AppColors.textSecondaryOf(context), size: 20),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _StatBox(
                            label: 'Height',
                            value: profile.heightUnit == HeightUnit.cm
                                ? '${profile.heightCm.round()}'
                                : formatHeight(profile.heightCm, profile.heightUnit),
                            unit: profile.heightUnit == HeightUnit.cm ? 'cm' : '',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StatBox(
                            label: 'Weight',
                            value: weightNumber(profile.weightKg, profile.weightUnit),
                            unit: profile.weightUnit.label,
                            highlighted: true,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StatBox(
                            label: 'Target',
                            value: weightNumber(profile.targetWeightKg, profile.weightUnit),
                            unit: profile.weightUnit.label,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _BmiCard(heightCm: profile.heightCm, weightKg: profile.weightKg),
              const SizedBox(height: 14),
              _ExerciseLevelCard(
                onTap: () => _push(context, MonthlyPlanScreen(mealService: mealService, tokenStorage: tokenStorage)),
              ),
              const SizedBox(height: 20),
              const SizedBox(height: 24),
              Text(
                'PREFERENCES & ACCOUNT',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondaryOf(context),
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: AppColors.cardOf(context),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    SettingsRow(
                      icon: Icons.dark_mode_outlined,
                      title: 'Theme (Dark/Light)',
                      trailing: Builder(
                        builder: (switchContext) => SquashSwitch(
                          key: const Key('theme-switch'),
                          // Not chosen yet: shows what the phone uses.
                          value: profile.darkTheme ?? Theme.of(context).brightness == Brightness.dark,
                          onChanged: (value) => switchThemeWithInk(
                            switchContext,
                            from: globalCenterOf(switchContext),
                            apply: () => provider.setDarkTheme(value),
                          ),
                        ),
                      ),
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    SettingsRow(
                      key: const Key('birthday-row'),
                      icon: Icons.cake_outlined,
                      title: 'Birthday',
                      subtitle: profile.dateOfBirth == null
                          ? 'Add your birthday'
                          : formatDateOfBirth(profile.dateOfBirth!),
                      trailing: const SettingsChevron(),
                      onTap: () => _editBirthday(context),
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    SettingsRow(
                      key: const Key('units-row'),
                      icon: Icons.straighten_rounded,
                      title: 'Units',
                      subtitle: 'Height in ${profile.heightUnit.label} · Weight in ${profile.weightUnit.label}',
                      trailing: const SettingsChevron(),
                      onTap: () => _editUnits(context),
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    SettingsRow(
                      key: const Key('export-report-row'),
                      icon: Icons.picture_as_pdf_outlined,
                      title: 'Export Report',
                      subtitle: 'Your diet as a PDF',
                      trailing: const SettingsChevron(),
                      onTap: () => _push(context, ExportReportScreen(tokenStorage: tokenStorage)),
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    SettingsRow(
                      key: const Key('notifications-row'),
                      icon: Icons.notifications_active_outlined,
                      title: 'Notifications',
                      subtitle: notificationSettingsSummary(notificationSettings),
                      trailing: const SettingsChevron(),
                      onTap: () => _push(
                        context,
                        NotificationSettingsScreen(mealService: mealService, tokenStorage: tokenStorage),
                      ),
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    SettingsRow(
                      icon: Icons.notifications_none_rounded,
                      title: 'Reminders',
                      trailing: const SettingsChevron(),
                      onTap: () => _push(
                        context,
                        RemindersScreen(mealService: mealService, tokenStorage: tokenStorage),
                      ),
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    SettingsRow(
                      icon: Icons.shield_outlined,
                      title: 'Account & Security',
                      trailing: const SettingsChevron(),
                      onTap: () => _push(
                        context,
                        AccountSecurityScreen(
                          mealService: mealService,
                          tokenStorage: tokenStorage,
                          userService: userService,
                        ),
                      ),
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    SettingsRow(
                      icon: Icons.delete_outline_rounded,
                      title: 'Delete Account',
                      titleColor: AppColors.error,
                      iconBackgroundColor: const Color(0xFFFCE8E8),
                      iconColor: AppColors.error,
                      onTap: () => _confirmDeleteAccount(context),
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    SettingsRow(
                      icon: Icons.description_outlined,
                      title: 'Terms & Conditions',
                      trailing: const SettingsChevron(),
                      onTap: () => _push(
                        context,
                        const LegalDocumentScreen(
                          title: 'Terms & Conditions',
                          body: termsAndConditionsText,
                        ),
                      ),
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    SettingsRow(
                      key: const Key('help-support-row'),
                      icon: Icons.help_outline_rounded,
                      title: 'Help & Support',
                      subtitle: 'FAQ, contact us, report a problem',
                      trailing: const SettingsChevron(),
                      onTap: () => _push(context, HelpSupportScreen(tokenStorage: tokenStorage)),
                    ),
                    Divider(height: 1, color: AppColors.borderOf(context)),
                    SettingsRow(
                      icon: Icons.info_outline_rounded,
                      title: 'About NutriX',
                      trailing: Text(
                        'v$appVersionName',
                        style: TextStyle(fontSize: 13, color: AppColors.textMutedOf(context)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => _confirmSignOut(context),
                  style: OutlinedButton.styleFrom(overlayColor: Colors.transparent, 
                    foregroundColor: AppColors.error,
                    backgroundColor: AppColors.surfaceOf(context),
                    side: BorderSide.none,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text('Sign Out', style: TextStyle(fontWeight: FontWeight.w700)),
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

/// The 30-day plan's level: suggested from the body stats, or the user's
/// own choice (saved on the account). Tap to see the plan and change it.
class _ExerciseLevelCard extends StatelessWidget {
  const _ExerciseLevelCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider>().profile;
    final exercises = context.watch<ExerciseProvider>();
    final level = exercises.planFor(profile).level;
    return InkWell(
      key: const Key('exercise-level-card'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.cardOf(context),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 4)),
          ],
        ),
        child: Row(
          children: [
            Icon(Icons.fitness_center_rounded, color: AppColors.accentOf(context)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Exercise Level',
                    style: TextStyle(fontSize: 13, color: AppColors.textSecondaryOf(context)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    level.label,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.textPrimaryOf(context)),
                  ),
                  Text(
                    exercises.chosenLevel == null ? 'Suggested for you' : 'Chosen by you',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
                  ),
                ],
              ),
            ),
            const SettingsChevron(),
          ],
        ),
      ),
    );
  }
}

class _BmiCard extends StatelessWidget {
  const _BmiCard({required this.heightCm, required this.weightKg});

  final double heightCm;
  final double weightKg;

  @override
  Widget build(BuildContext context) {
    final bmi = calculateBmi(heightCm: heightCm, weightKg: weightKg);
    final category = bmiCategory(bmi);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.cardOf(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: category.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.monitor_weight_outlined, color: category.color, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Body Mass Index (BMI)',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context)),
                ),
                const SizedBox(height: 2),
                Text(
                  'BMI: ${bmi.toStringAsFixed(1)} — ${category.label}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: category.color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({
    required this.label,
    required this.value,
    required this.unit,
    this.highlighted = false,
  });

  final String label;
  final String value;
  final String unit;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: highlighted ? AppColors.primaryLight : AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context))),
          const SizedBox(height: 4),
          // Pounds ("158.7 lb") and feet/inches are wider than kg/cm:
          // shrink to fit the box instead of overflowing.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: highlighted ? AppColors.primary : AppColors.textPrimaryOf(context),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Text(unit, style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context))),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _PhotoAction { adjust, camera, gallery, remove }

typedef ProfilePhotoPicker = Future<Uint8List?> Function(ImageSource source);

typedef ProfilePhotoAdjuster = Future<Uint8List?> Function(BuildContext context, Uint8List bytes);

/// Opens the camera/gallery and returns the photo shrunk to at most 1280px
/// (JPEG ~85%) — big enough to zoom in on in "Adjust photo", which then
/// saves a 512px square. Null if cancelled.
Future<Uint8List?> pickResizedPhoto(ImageSource source) async {
  final file = await ImagePicker().pickImage(source: source, maxWidth: 1280, maxHeight: 1280, imageQuality: 85);
  return file?.readAsBytes();
}
