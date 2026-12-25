import 'dart:async';

import 'package:wakelock_plus/wakelock_plus.dart';

/// Keeps the phone's screen from turning off while [on] (the workout timer,
/// Scan Food and the barcode scanner), then lets it sleep again. Never
/// throws: where the platform can't do it (tests, some desktops) nothing
/// happens.
void keepScreenOn(bool on) {
  try {
    unawaited(WakelockPlus.toggle(enable: on).catchError((Object _) {}));
  } catch (_) {}
}
