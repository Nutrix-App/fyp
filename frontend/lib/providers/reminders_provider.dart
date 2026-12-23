import 'package:flutter/foundation.dart';

import '../models/meal_reminder.dart';
import '../models/notification_settings.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/reminder_notifications.dart';
import '../services/reminder_service.dart';
import '../services/token_storage.dart';

/// What happened when a reminder was changed.
enum ReminderSaveResult {
  saved,

  /// Not saved (offline, server error). The change was undone on screen.
  failed,

  /// Saved, but the phone blocks NutriX notifications, so it won't ring.
  savedButNotificationsBlocked,
}

/// Meal reminders, saved on the account (`/api/reminders`) and shown as
/// daily phone notifications.
///
/// Without a [ReminderService] it works only in memory, starting from the
/// same 4 reminders (all OFF) a new account gets — widget tests that don't
/// care about reminders use it that way.
///
/// Changes show on screen at once; if saving fails they are undone and the
/// method returns [ReminderSaveResult.failed] so the screen can say so.
/// After every successful change the phone's notifications are rebuilt.
///
/// The Profile -> Notifications switches ([settings]) are saved the same
/// way. They only pause: the phone gets no meal reminders while the master
/// switch or "Meal reminders" is off, and no birthday wish while the master
/// switch or "Birthday wish" is off, but every reminder keeps its own
/// on/off, so turning a switch back on restores everything.
///
/// [reset] (sign-out / account deletion) clears the list and cancels every
/// scheduled notification.
class RemindersProvider extends ChangeNotifier {
  RemindersProvider({ReminderService? service, TokenStorage? tokenStorage, ReminderNotifications? notifications})
    : _service = service,
      _tokenStorage = tokenStorage ?? (service == null ? null : SecureTokenStorage()),
      _notifications = notifications {
    if (service == null) _reminders.addAll(defaultMealReminders);
  }

  final ReminderService? _service;
  final TokenStorage? _tokenStorage;
  final ReminderNotifications? _notifications;

  final List<MealReminder> _reminders = [];
  List<MealReminder> get reminders => List.unmodifiable(_reminders);

  NotificationSettings _settings = const NotificationSettings();
  NotificationSettings get settings => _settings;

  // The last birthday handed to [syncBirthday], so a settings change can
  // put the wish back (or take it off) without asking the screens again.
  bool _birthdayKnown = false;
  DateTime? _birthdayDob;
  String _birthdayName = '';

  bool _loaded = false;
  bool _isLoading = false;
  String? _loadError;
  bool get isLoading => _isLoading;
  String? get loadError => _loadError;

  // Bumped by every change, so a load that started before a change knows
  // its answer may be stale and fetches again.
  int _revision = 0;
  int _localIds = 0;

  Future<String> _token() async {
    final token = await _tokenStorage!.readToken();
    if (token == null) throw const AuthException('Please log in again.');
    return token;
  }

  Future<void> load() async {
    final service = _service;
    if (service == null) return;
    _isLoading = true;
    _loadError = null;
    notifyListeners();
    try {
      final token = await _token();
      RemindersSnapshot saved;
      var attempts = 0;
      do {
        final revisionAtStart = _revision;
        saved = await service.getAll(token: token);
        attempts += 1;
        if (revisionAtStart == _revision) break;
      } while (attempts < 2);
      _replaceAll(saved.reminders);
      _settings = saved.settings;
      _loaded = true;
      await _reschedule();
    } on AuthException catch (e) {
      _loadError = e.message;
    } catch (_) {
      _loadError = 'Could not load your reminders. Please try again.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Fetch only if nothing has been loaded yet this session.
  Future<void> ensureLoaded() {
    if (_loaded || _isLoading || _service == null) return Future<void>.value();
    return load();
  }

  void _replaceAll(List<MealReminder> list) {
    _reminders
      ..clear()
      ..addAll(list);
  }

  void _sort() => _reminders.sort((a, b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute));

  /// Rebuilds the phone's notifications from the reminders and the
  /// switches. A failure here never undoes a save.
  Future<void> _reschedule() async {
    try {
      await _notifications?.scheduleAll([
        for (final r in reminders)
          if (r.isWorkout ? _settings.workoutRemindersActive : _settings.mealRemindersActive) r,
      ]);
    } catch (e) {
      debugPrint('Could not schedule reminder notifications: $e');
    }
    if (_birthdayKnown) await _scheduleBirthday();
  }

  Future<void> _scheduleBirthday() async {
    try {
      await _notifications?.scheduleBirthday(
        dateOfBirth: _settings.birthdayWishActive ? _birthdayDob : null,
        name: _birthdayName,
      );
    } catch (e) {
      debugPrint('Could not schedule the birthday notification: $e');
    }
  }

  /// How long after leaving an unfinished setup the reminder comes.
  static const setupReminderDelay = Duration(hours: 24);

  /// Setup is not finished: a notification [setupReminderDelay] from now
  /// (moved on every time the user works on it). [askPermission] asks the
  /// phone first (Android 13+ / iOS need it).
  Future<void> remindToFinishSetup({bool askPermission = false, DateTime? now}) async {
    if (askPermission) await _askPermission();
    try {
      await _notifications?.scheduleSetupReminder((now ?? DateTime.now()).add(setupReminderDelay));
    } catch (e) {
      debugPrint('Could not schedule the setup reminder: $e');
    }
  }

  /// Setup is finished: no reminder.
  Future<void> setupFinished() async {
    try {
      await _notifications?.scheduleSetupReminder(null);
    } catch (e) {
      debugPrint('Could not cancel the setup reminder: $e');
    }
  }

  Future<bool> _askPermission() async {
    try {
      return await _notifications?.requestPermission() ?? true;
    } catch (_) {
      return false;
    }
  }

  /// Saves one change. [undo] puts the screen back if saving fails.
  Future<ReminderSaveResult> _save(
    Future<List<MealReminder>> Function(ReminderService service, String token) send,
    VoidCallback undo, {
    bool needsPermission = false,
  }) async {
    _revision += 1;
    notifyListeners();
    final service = _service;
    if (service != null) {
      try {
        _replaceAll(await send(service, await _token()));
        notifyListeners();
      } catch (_) {
        undo();
        notifyListeners();
        return ReminderSaveResult.failed;
      }
    }
    final allowed = needsPermission ? await _askPermission() : true;
    await _reschedule();
    return allowed ? ReminderSaveResult.saved : ReminderSaveResult.savedButNotificationsBlocked;
  }

  /// Adds a reminder (turned on) and returns how it went.
  Future<ReminderSaveResult> add({required String mealType, required int hour, required int minute}) {
    final temp = MealReminder(
      id: 'local-${_localIds++}',
      mealType: mealType,
      hour: hour,
      minute: minute,
      enabled: true,
    );
    _reminders.add(temp);
    _sort();
    return _save(
      (service, token) async =>
          (await service.addReminder(token: token, mealType: mealType, hour: hour, minute: minute)).reminders,
      () => _reminders.removeWhere((r) => r.id == temp.id),
      needsPermission: true,
    );
  }

  Future<ReminderSaveResult> setEnabled(String id, bool enabled) {
    final index = _reminders.indexWhere((r) => r.id == id);
    if (index < 0) return Future.value(ReminderSaveResult.failed);
    final before = _reminders[index];
    _reminders[index] = before.copyWith(enabled: enabled);
    return _save(
      (service, token) => service.setEnabled(token: token, id: id, enabled: enabled),
      () {
        final i = _reminders.indexWhere((r) => r.id == id);
        if (i >= 0) _reminders[i] = before;
      },
      needsPermission: enabled,
    );
  }

  /// Changes when a reminder rings.
  Future<ReminderSaveResult> setTime(String id, {required int hour, required int minute}) {
    final index = _reminders.indexWhere((r) => r.id == id);
    if (index < 0) return Future.value(ReminderSaveResult.failed);
    final before = _reminders[index];
    if (before.hour == hour && before.minute == minute) return Future.value(ReminderSaveResult.saved);
    _reminders[index] = before.copyWith(hour: hour, minute: minute);
    _sort();
    return _save(
      (service, token) => service.setTime(token: token, id: id, hour: hour, minute: minute),
      () {
        final i = _reminders.indexWhere((r) => r.id == id);
        if (i >= 0) _reminders[i] = before;
        _sort();
      },
    );
  }

  Future<ReminderSaveResult> remove(String id) {
    final index = _reminders.indexWhere((r) => r.id == id);
    if (index < 0) return Future.value(ReminderSaveResult.failed);
    final removed = _reminders.removeAt(index);
    return _save(
      (service, token) => service.deleteReminder(token: token, id: id),
      () {
        _reminders.add(removed);
        _sort();
      },
    );
  }

  /// Changes the Notifications switches (only the ones given) and returns
  /// how it went. Turning one on asks for permission to show notifications.
  Future<ReminderSaveResult> updateSettings({
    bool? enabled,
    bool? mealReminders,
    bool? birthdayWish,
    bool? workoutReminders,
  }) async {
    final before = _settings;
    _settings = before.copyWith(
      enabled: enabled,
      mealReminders: mealReminders,
      birthdayWish: birthdayWish,
      workoutReminders: workoutReminders,
    );
    if (_settings == before) return ReminderSaveResult.saved;
    final turnedOn =
        (enabled ?? false) && !before.enabled ||
        (mealReminders ?? false) && !before.mealReminders ||
        (workoutReminders ?? false) && !before.workoutReminders ||
        (birthdayWish ?? false) && !before.birthdayWish;
    _revision += 1;
    notifyListeners();
    final service = _service;
    if (service != null) {
      try {
        _settings = await service.updateSettings(
          token: await _token(),
          enabled: enabled,
          mealReminders: mealReminders,
          birthdayWish: birthdayWish,
          workoutReminders: workoutReminders,
        );
        notifyListeners();
      } catch (_) {
        _settings = before;
        notifyListeners();
        return ReminderSaveResult.failed;
      }
    }
    final allowed = turnedOn ? await _askPermission() : true;
    await _reschedule();
    return allowed ? ReminderSaveResult.saved : ReminderSaveResult.savedButNotificationsBlocked;
  }

  /// Schedules (or, for a null [dateOfBirth], cancels) the yearly birthday
  /// wish on this phone — unless the Notifications switches have it off.
  /// With [askPermission] it first asks for permission to show
  /// notifications (used when the user just entered the date) and returns
  /// false if the phone blocks them; otherwise it never prompts.
  Future<bool> syncBirthday({
    required DateTime? dateOfBirth,
    required String name,
    bool askPermission = false,
  }) async {
    _birthdayKnown = true;
    _birthdayDob = dateOfBirth;
    _birthdayName = name;
    final wanted = dateOfBirth != null && _settings.birthdayWishActive;
    final allowed = askPermission && wanted ? await _askPermission() : true;
    await _scheduleBirthday();
    return allowed;
  }

  /// Sign-out / account deletion: forget this user's reminders and stop
  /// their notifications on this phone.
  Future<void> reset() async {
    _reminders.clear();
    if (_service == null) _reminders.addAll(defaultMealReminders);
    _settings = const NotificationSettings();
    _birthdayKnown = false;
    _birthdayDob = null;
    _birthdayName = '';
    _loaded = false;
    _loadError = null;
    _revision += 1;
    notifyListeners();
    try {
      await _notifications?.cancelAll();
    } catch (e) {
      debugPrint('Could not cancel reminder notifications: $e');
    }
  }
}
