import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'navigation/route_names.dart';
import 'providers/dashboard_provider.dart';
import 'providers/history_provider.dart';
import 'providers/insights_provider.dart';
import 'providers/profile_provider.dart';
import 'screens/splash_screen.dart';
import 'theme/app_theme.dart';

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
            navigatorObservers: [routeObserver],
            home: const SplashScreen(),
          );
        },
      ),
    );
  }
}
