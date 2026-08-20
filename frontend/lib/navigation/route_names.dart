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
