import 'package:flutter/widgets.dart';

/// Named routes used only so nested screens (Reminders, Account &
/// Security, Change Email, Stats Edit) can pop back to a specific
/// ancestor via `Navigator.popUntil`, regardless of nesting depth.
const String profileRouteName = '/profile';

/// Lets HomeScreen (via RouteAware) know when it's become visible again
/// after a route pushed on top of it gets popped — e.g. returning from
/// Confirm & Log after logging a meal — so it can refetch instead of
/// showing stale totals until the next full app restart.
final routeObserver = RouteObserver<PageRoute<void>>();

/// The app's single Navigator key — lets the root-level floating NutriBot
/// chat bubble (which lives in `MaterialApp.builder`, above the Navigator)
/// open the chat sheet with a context that has a Navigator + the app
/// providers in scope.
final appNavigatorKey = GlobalKey<NavigatorState>();

/// Whether the global floating chat bubble should be shown. Toggled `true`
/// once HomeScreen is installed as the navigator root (post-login / post-
/// setup) and `false` on sign-out / account deletion — so the bubble never
/// shows on Splash / Onboarding / auth / User-Setup.
final chatBubbleVisible = ValueNotifier<bool>(false);

/// True while the screen on top has the bottom nav bar (Home, History,
/// Exercise, Profile, Reminders...). The chat bubble only shows then:
/// screens without the bar (Manual Log, Scan, Confirm & Log, Export, the
/// workout timer...) have their own button at the bottom, which the bubble
/// would cover. [AppBottomNav] keeps this up to date.
final bottomNavOnScreen = ValueNotifier<bool>(false);

/// Goes up each time meals are logged outside a pushed screen (NutriBot's
/// chat overlay pops no route), so Home and History can fetch again.
final mealsChanged = ValueNotifier<int>(0);
