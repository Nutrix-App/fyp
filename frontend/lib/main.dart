import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
import 'widgets/floating_chat_bubble.dart';

void main() {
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
        ChangeNotifierProvider(create: (_) => ChatProvider()),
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
      ],
      child: Consumer<ProfileProvider>(
        builder: (context, profileProvider, _) {
          return MaterialApp(
            title: 'NutriX',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: profileProvider.profile.darkTheme ? ThemeMode.dark : ThemeMode.light,
            navigatorKey: appNavigatorKey,
            navigatorObservers: [routeObserver],
            // The persistent floating NutriBot chat bubble lives above the
            // Navigator so it stays put across screens.
            builder: (context, child) => ChatBubbleHost(child: child ?? const SizedBox.shrink()),
            home: const SplashScreen(),
          );
        },
      ),
    );
  }
}
