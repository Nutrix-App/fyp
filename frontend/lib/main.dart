import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'config/api_config.dart';
import 'navigation/chat_overlay_closer.dart';
import 'navigation/route_names.dart';
import 'providers/chat_provider.dart';
import 'providers/dashboard_provider.dart';
import 'providers/exercise_provider.dart';
import 'providers/history_provider.dart';
import 'providers/insights_provider.dart';
import 'providers/profile_provider.dart';
import 'providers/reminders_provider.dart';
import 'screens/splash_screen.dart';
import 'services/exercise_service.dart';
import 'services/reminder_notifications.dart';
import 'services/reminder_service.dart';
import 'services/token_storage.dart';
import 'theme/app_theme.dart';
import 'utils/today_workout.dart';
import 'widgets/floating_chat_bubble.dart';
import 'widgets/keyboard_dismisser.dart';
import 'widgets/safe_insets_floor.dart';
import 'widgets/theme_ink_transition.dart';

void main() {
  // A release APK without an https server address stops here (see ApiConfig).
  ApiConfig.checkReleaseUrl();
  runApp(const NutriXApp());
}

class NutriXApp extends StatelessWidget {
  const NutriXApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => DashboardProvider()),
        ChangeNotifierProvider(create: (_) => HistoryProvider()),
        ChangeNotifierProvider(create: (_) => InsightsProvider()),
        // Saved to the account (/api/exercise); loaded once Home opens.
        ChangeNotifierProvider(
          create: (_) => ExerciseProvider(service: ExerciseService(), tokenStorage: SecureTokenStorage()),
        ),
        // Saved to the account (/api/reminders) + daily phone notifications.
        ChangeNotifierProvider(
          create: (_) => RemindersProvider(
            service: ReminderService(),
            tokenStorage: SecureTokenStorage(),
            notifications: LocalReminderNotifications(),
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => ProfileProvider()..loadPersistedTheme(),
        ),
        // After the two above: it reads today's workout from them.
        ChangeNotifierProvider(
          create: (context) => ChatProvider(
            workoutContext: () {
              final exercises = context.read<ExerciseProvider>();
              if (!exercises.isReady) return null;
              return todayWorkoutFor(context.read<ProfileProvider>().profile, exercises).toJson();
            },
          ),
        ),
      ],
      child: Consumer<ProfileProvider>(
        builder: (context, profileProvider, _) {
          return MaterialApp(
            title: 'NutriX',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            // Follows the phone (light or dark) until the user picks one in Profile.
            themeMode: switch (profileProvider.profile.darkTheme) {
              null => ThemeMode.system,
              true => ThemeMode.dark,
              false => ThemeMode.light,
            },
            navigatorKey: appNavigatorKey,
            navigatorObservers: [routeObserver, chatOverlayCloser],
            // The persistent floating NutriBot chat bubble lives above the
            // Navigator so it stays put across screens.
            // ThemeInkHost (outermost) spreads a theme change like ink.
            builder: (context, child) => ThemeInkHost(
              key: themeInkHostKey,
              // Keeps every screen clear of the notch and gesture bar, also in Chrome.
              // KeyboardDismisser: tapping empty space or dragging a list closes the keyboard.
              child: KeyboardDismisser(
                child: SafeInsetsFloor(child: ChatBubbleHost(child: child ?? const SizedBox.shrink())),
              ),
            ),
            home: const SplashScreen(),
          );
        },
      ),
    );
  }
}
