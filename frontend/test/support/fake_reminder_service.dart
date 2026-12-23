import 'package:nutrix/models/meal_reminder.dart';
import 'package:nutrix/models/notification_settings.dart';
import 'package:nutrix/services/auth_service.dart' show AuthException;
import 'package:nutrix/services/reminder_notifications.dart';
import 'package:nutrix/services/reminder_service.dart';

/// In-memory stand-in for the `/api/reminders` backend. A new "account"
/// starts with the 4 default reminders, all OFF. Set [failWrites] /
/// [failReads] to simulate a lost connection.
class FakeReminderService extends ReminderService {
  FakeReminderService({List<MealReminder>? initial, this.settings = const NotificationSettings()})
    : _list = [
        for (final (i, r) in (initial ?? defaultMealReminders).indexed) r.copyWith(id: 'srv-$i'),
      ];

  final List<MealReminder> _list;
  List<MealReminder> get saved => List.unmodifiable(_list);

  /// The saved Notifications switches.
  NotificationSettings settings;

  bool failWrites = false;
  bool failReads = false;
  int writes = 0;
  int reads = 0;
  int _nextId = 100;
  final List<String> tokensSeen = [];

  static const _offline = AuthException('Could not connect to the server. Check your connection and try again.');

  List<MealReminder> _sorted() =>
      [..._list]..sort((a, b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute));

  void _write(String token) {
    tokensSeen.add(token);
    if (failWrites) throw _offline;
    writes += 1;
  }

  @override
  Future<List<MealReminder>> getReminders({required String token}) async {
    tokensSeen.add(token);
    if (failReads) throw _offline;
    reads += 1;
    return _sorted();
  }

  @override
  Future<RemindersSnapshot> getAll({required String token}) async =>
      RemindersSnapshot(await getReminders(token: token), settings);

  @override
  Future<NotificationSettings> updateSettings({
    required String token,
    bool? enabled,
    bool? mealReminders,
    bool? birthdayWish,
    bool? workoutReminders,
  }) async {
    _write(token);
    settings = settings.copyWith(enabled: enabled, mealReminders: mealReminders, birthdayWish: birthdayWish, workoutReminders: workoutReminders);
    return settings;
  }

  @override
  Future<AddReminderResult> addReminder({
    required String token,
    required String mealType,
    required int hour,
    required int minute,
    bool enabled = true,
  }) async {
    _write(token);
    final id = 'srv-${_nextId++}';
    _list.add(MealReminder(id: id, mealType: mealType, hour: hour, minute: minute, enabled: enabled));
    return AddReminderResult(_sorted(), id);
  }

  @override
  Future<List<MealReminder>> setEnabled({required String token, required String id, required bool enabled}) async {
    _write(token);
    final i = _list.indexWhere((r) => r.id == id);
    if (i < 0) throw const AuthException('Reminder not found', statusCode: 404);
    _list[i] = _list[i].copyWith(enabled: enabled);
    return _sorted();
  }

  @override
  Future<List<MealReminder>> setTime({
    required String token,
    required String id,
    required int hour,
    required int minute,
  }) async {
    _write(token);
    final i = _list.indexWhere((r) => r.id == id);
    if (i < 0) throw const AuthException('Reminder not found', statusCode: 404);
    _list[i] = _list[i].copyWith(hour: hour, minute: minute);
    return _sorted();
  }

  @override
  Future<List<MealReminder>> deleteReminder({required String token, required String id}) async {
    _write(token);
    final before = _list.length;
    _list.removeWhere((r) => r.id == id);
    if (_list.length == before) throw const AuthException('Reminder not found', statusCode: 404);
    return _sorted();
  }
}

/// Records what would be scheduled on the phone instead of calling the plugin.
class FakeReminderNotifications implements ReminderNotifications {
  bool permissionGranted = true;
  int permissionRequests = 0;
  int cancelAllCalls = 0;

  /// The enabled reminders from the last [scheduleAll] (null = never called).
  List<MealReminder>? scheduled;

  @override
  Future<bool> requestPermission() async {
    permissionRequests += 1;
    return permissionGranted;
  }

  @override
  Future<void> scheduleAll(List<MealReminder> reminders) async {
    scheduled = reminders.where((r) => r.enabled).toList();
  }

  /// The last [scheduleBirthday] call (null = never called).
  ({DateTime? dateOfBirth, String name})? birthday;
  int birthdayCalls = 0;

  @override
  Future<void> scheduleBirthday({required DateTime? dateOfBirth, required String name}) async {
    birthdayCalls += 1;
    birthday = (dateOfBirth: dateOfBirth, name: name);
  }

  /// The last [scheduleSetupReminder] time (null = none / cancelled).
  DateTime? setupReminderAt;
  int setupReminderCalls = 0;

  @override
  Future<void> scheduleSetupReminder(DateTime? at) async {
    setupReminderCalls += 1;
    setupReminderAt = at;
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls += 1;
    setupReminderAt = null;
    scheduled = [];
    birthday = null;
  }
}
