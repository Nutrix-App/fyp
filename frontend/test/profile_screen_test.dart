import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:nutrix/theme/app_colors.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/screens/monthly_plan_screen.dart';
import 'package:nutrix/utils/monthly_plan.dart';
import 'package:nutrix/providers/chat_provider.dart';
import 'package:nutrix/providers/dashboard_provider.dart';
import 'package:nutrix/providers/exercise_provider.dart';
import 'package:nutrix/providers/reminders_provider.dart';
import 'package:nutrix/providers/history_provider.dart';
import 'package:nutrix/providers/profile_provider.dart';
import 'package:nutrix/models/notification_settings.dart';
import 'package:nutrix/screens/help_support_screen.dart';
import 'package:nutrix/screens/notification_settings_screen.dart';
import 'package:nutrix/screens/profile_screen.dart';
import 'package:nutrix/services/user_service.dart';
import 'package:nutrix/utils/birthday.dart';
import 'package:nutrix/utils/units.dart';
import 'package:nutrix/widgets/date_of_birth_picker.dart';
import 'package:nutrix/widgets/squash_switch.dart';

import 'support/fake_reminder_service.dart';
import 'support/fake_token_storage.dart';
import 'support/fake_user_service.dart';
import 'support/tiny_image.dart';

void main() {
  Widget wrap({
    UserService? userService,
    FakeTokenStorage? tokenStorage,
    ProfilePhotoPicker? photoPicker,
    ProfilePhotoAdjuster? photoAdjuster,
    DateOfBirthPicker? dateOfBirthPicker,
    RemindersProvider? reminders,
  }) => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => DashboardProvider()),
      ChangeNotifierProvider(create: (_) => HistoryProvider()),
      ChangeNotifierProvider(create: (_) => ProfileProvider()),
      ChangeNotifierProvider(create: (_) => ChatProvider()),
      ChangeNotifierProvider(create: (_) => ExerciseProvider()),
      ChangeNotifierProvider(create: (_) => reminders ?? RemindersProvider()),
    ],
    child: MaterialApp(
      home: ProfileScreen(
        userService: userService,
        tokenStorage: tokenStorage,
        photoPicker: photoPicker,
        // Pass the photo straight through unless a test checks this step.
        photoAdjuster: photoAdjuster ?? (_, bytes) async => bytes,
        dateOfBirthPicker: dateOfBirthPicker,
      ),
    ),
  );

  Future<void> pumpTall(
    WidgetTester tester, {
    UserService? userService,
    FakeTokenStorage? tokenStorage,
    ProfilePhotoPicker? photoPicker,
    ProfilePhotoAdjuster? photoAdjuster,
    DateOfBirthPicker? dateOfBirthPicker,
    RemindersProvider? reminders,
  }) async {
    tester.view.physicalSize = const Size(420, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      wrap(
        userService: userService,
        tokenStorage: tokenStorage,
        photoPicker: photoPicker,
        photoAdjuster: photoAdjuster,
        dateOfBirthPicker: dateOfBirthPicker,
        reminders: reminders,
      ),
    );
  }

  testWidgets('shows profile identity, stats, and settings sections', (tester) async {
    await pumpTall(tester);

    expect(find.text('Scheeza'), findsWidgets); // heading + avatar initial context
    expect(find.text('scheeza.wellness@email.com'), findsOneWidget);
    expect(find.text('Current Stats'), findsOneWidget);
    expect(find.text('175'), findsOneWidget);
    expect(find.text('72'), findsOneWidget);
    expect(find.text('70'), findsOneWidget);
    expect(find.text('Health Profile'), findsNothing);
    expect(find.text('Add Condition'), findsNothing);
    expect(find.text('Exercise Level'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Suggested for you'), findsOneWidget);
    expect(find.text('Theme (Dark/Light)'), findsOneWidget);
    expect(find.text('Reminders'), findsOneWidget);
    expect(find.text('Account & Security'), findsOneWidget);
    expect(find.text('Delete Account'), findsOneWidget);
    expect(find.text('About NutriX'), findsOneWidget);
    expect(find.text('v1.0.0'), findsOneWidget);
    expect(find.text('Sign Out'), findsOneWidget);
  });

  testWidgets('shows the BMI card computed from height/weight, color-coded by category', (
    tester,
  ) async {
    await pumpTall(tester);

    // Dummy profile: 175cm/72kg -> BMI 23.5 -> Healthy range.
    expect(find.text('Body Mass Index (BMI)'), findsOneWidget);
    expect(find.text('BMI: 23.5 — Healthy range'), findsOneWidget);
  });

  testWidgets('the exercise level opens the plan, and a chosen level shows here', (tester) async {
    await pumpTall(tester);
    final context = tester.element(find.byType(ProfileScreen));
    await context.read<ExerciseProvider>().chooseMonthlyLevel(PlanLevel.moderate);
    await tester.pump();
    expect(find.text('Moderate'), findsOneWidget);
    expect(find.text('Chosen by you'), findsOneWidget);

    await tester.tap(find.byKey(const Key('exercise-level-card')));
    await tester.pumpAndSettle();
    expect(find.byType(MonthlyPlanScreen), findsOneWidget);
  });

  testWidgets('camera badge on the photo opens a photo-source picker sheet', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.byKey(const Key('profile-photo-badge')));
    await tester.pumpAndSettle();

    expect(find.text('Take Photo'), findsOneWidget);
    expect(find.text('Choose from Gallery'), findsOneWidget);
  });

  group('birthday', () {
    ProfileProvider profileOf(WidgetTester tester) =>
        tester.element(find.byType(ProfileScreen)).read<ProfileProvider>();

    Future<void> tapBirthday(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('birthday-row')));
      await tester.pumpAndSettle();
    }

    testWidgets('the row invites adding a birthday when none is saved', (tester) async {
      await pumpTall(tester);
      expect(find.text('Birthday'), findsOneWidget);
      expect(find.text('Add your birthday'), findsOneWidget);
    });

    testWidgets('a picked date is saved, shown, and the yearly wish is scheduled', (tester) async {
      final phone = FakeReminderNotifications();
      await pumpTall(
        tester,
        userService: fakeUserService(),
        tokenStorage: FakeTokenStorage()..savedToken = 't',
        dateOfBirthPicker: (_, _) async => DateTime(2000, 12, 14),
        reminders: RemindersProvider(notifications: phone),
      );

      await tapBirthday(tester);

      expect(find.text('14 Dec 2000'), findsOneWidget);
      expect(find.text('Birthday saved.'), findsOneWidget);
      final profile = profileOf(tester).profile;
      expect(profile.dateOfBirth, DateTime(2000, 12, 14));
      expect(profile.age, ageOn(DateTime(2000, 12, 14), DateTime.now()));
      expect(phone.permissionRequests, 1);
      expect(phone.birthday!.dateOfBirth, DateTime(2000, 12, 14));
      expect(phone.birthday!.name, 'Jane Doe');
    });

    testWidgets('saved, but blocked notifications are mentioned', (tester) async {
      await pumpTall(
        tester,
        userService: fakeUserService(),
        tokenStorage: FakeTokenStorage()..savedToken = 't',
        dateOfBirthPicker: (_, _) async => DateTime(2000, 12, 14),
        reminders: RemindersProvider(notifications: FakeReminderNotifications()..permissionGranted = false),
      );

      await tapBirthday(tester);

      expect(find.textContaining('notifications are off for NutriX'), findsOneWidget);
      expect(find.text('14 Dec 2000'), findsOneWidget);
    });

    testWidgets('a backend error keeps the old value and shows a message', (tester) async {
      final phone = FakeReminderNotifications();
      await pumpTall(
        tester,
        userService: failingUserService(statusCode: 400, message: 'Date of birth cannot be in the future'),
        tokenStorage: FakeTokenStorage()..savedToken = 't',
        dateOfBirthPicker: (_, _) async => DateTime(2000, 12, 14),
        reminders: RemindersProvider(notifications: phone),
      );

      await tapBirthday(tester);

      expect(find.text("Couldn't save your birthday. Date of birth cannot be in the future"), findsOneWidget);
      expect(find.text('Add your birthday'), findsOneWidget);
      expect(profileOf(tester).profile.dateOfBirth, isNull);
      expect(phone.birthdayCalls, 0);
    });

    testWidgets('cancelling the picker changes nothing', (tester) async {
      final photos = FakePhotoStore();
      await pumpTall(
        tester,
        userService: fakeUserService(photos: photos),
        tokenStorage: FakeTokenStorage()..savedToken = 't',
        dateOfBirthPicker: (_, _) async => null,
      );

      await tapBirthday(tester);

      expect(find.text('Add your birthday'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });
  });

  group('notifications row', () {
    testWidgets('shows the saved state and opens the Notifications screen', (tester) async {
      await pumpTall(
        tester,
        reminders: RemindersProvider(
          service: FakeReminderService(settings: const NotificationSettings(enabled: false)),
          tokenStorage: FakeTokenStorage()..savedToken = 't',
          notifications: FakeReminderNotifications(),
        ),
      );
      final reminders = tester.element(find.byType(ProfileScreen)).read<RemindersProvider>();
      await reminders.load();
      await tester.pump();

      expect(find.descendant(of: find.byKey(const Key('notifications-row')), matching: find.text('Paused')), findsOneWidget);

      await tester.tap(find.byKey(const Key('notifications-row')));
      await tester.pumpAndSettle();
      expect(find.byType(NotificationSettingsScreen), findsOneWidget);
    });
  });

  testWidgets('Help & Support opens its screen, and About shows the real app version', (tester) async {
    await pumpTall(tester);

    expect(find.text('v1.0.0'), findsOneWidget);
    await tester.tap(find.byKey(const Key('help-support-row')));
    await tester.pumpAndSettle();
    expect(find.byType(HelpSupportScreen), findsOneWidget);
  });

  group('units', () {
    ProfileProvider profileOf(WidgetTester tester) =>
        tester.element(find.byType(ProfileScreen)).read<ProfileProvider>();

    Future<void> pickUnits(WidgetTester tester, {required String height, required String weight}) async {
      await tester.tap(find.byKey(const Key('units-row')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('height-unit-$height')));
      await tester.tap(find.byKey(Key('weight-unit-$weight')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('save-units')));
      await tester.pumpAndSettle();
    }

    testWidgets('the row shows the saved units and the stat boxes use them', (tester) async {
      await pumpTall(tester);
      expect(find.text('Height in cm · Weight in kg'), findsOneWidget);
      expect(find.text('175'), findsOneWidget);
      expect(find.text('72'), findsOneWidget);

      profileOf(tester).setUnits(heightUnit: HeightUnit.ftIn, weightUnit: WeightUnit.lb);
      await tester.pump();

      expect(find.text('Height in ft/in · Weight in lb'), findsOneWidget);
      expect(find.text("5' 9\""), findsOneWidget);
      expect(find.text('158.7'), findsOneWidget); // 72 kg
      expect(find.text('154.3'), findsOneWidget); // 70 kg target
    });

    testWidgets('picking new units saves them to the account', (tester) async {
      await pumpTall(tester, userService: fakeUserService(), tokenStorage: FakeTokenStorage()..savedToken = 't');

      await pickUnits(tester, height: 'ftin', weight: 'lb');

      expect(find.text('Units saved.'), findsOneWidget);
      expect(find.text('Height in ft/in · Weight in lb'), findsOneWidget);
      expect(profileOf(tester).profile.heightUnit, HeightUnit.ftIn);
      expect(profileOf(tester).profile.weightUnit, WeightUnit.lb);
    });

    testWidgets('a backend error keeps the old units and shows a message', (tester) async {
      await pumpTall(
        tester,
        userService: failingUserService(statusCode: 500, message: 'Server error'),
        tokenStorage: FakeTokenStorage()..savedToken = 't',
      );

      await pickUnits(tester, height: 'ftin', weight: 'lb');

      expect(find.text("Couldn't save your units. Server error"), findsOneWidget);
      expect(find.text('Height in cm · Weight in kg'), findsOneWidget);
      expect(profileOf(tester).profile.heightUnit, HeightUnit.cm);
    });
  });

  group('profile photo saved to the account', () {
    final picked = tinyPng;
    ProfileProvider profileOf(WidgetTester tester) =>
        tester.element(find.byType(ProfileScreen)).read<ProfileProvider>();

    Future<void> choose(WidgetTester tester, String option) async {
      await tester.tap(find.byKey(const Key('profile-photo-badge')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option));
      await tester.pumpAndSettle();
    }

    testWidgets('a picked photo is uploaded, then shown', (tester) async {
      final photos = FakePhotoStore();
      ImageSource? usedSource;
      await pumpTall(
        tester,
        userService: fakeUserService(photos: photos),
        tokenStorage: FakeTokenStorage()..savedToken = 't',
        photoPicker: (source) async {
          usedSource = source;
          return picked;
        },
      );

      await choose(tester, 'Choose from Gallery');

      expect(usedSource, ImageSource.gallery);
      expect(photos.uploads, 1);
      expect(photos.lastUploadContentType, startsWith('multipart/form-data'));
      expect(String.fromCharCodes(photos.bytes!), contains(String.fromCharCodes(picked)));
      expect(profileOf(tester).photoBytes, picked);
    });

    testWidgets('the picked photo goes through "Adjust photo", and the framed one is saved', (tester) async {
      final photos = FakePhotoStore();
      final framed = Uint8List.fromList([...tinyPng]);
      Uint8List? adjusted;
      await pumpTall(
        tester,
        userService: fakeUserService(photos: photos),
        tokenStorage: FakeTokenStorage()..savedToken = 't',
        photoPicker: (_) async => picked,
        photoAdjuster: (_, bytes) async {
          adjusted = bytes;
          return framed;
        },
      );

      await choose(tester, 'Choose from Gallery');

      expect(adjusted, picked);
      expect(photos.uploads, 1);
      expect(identical(profileOf(tester).photoBytes, framed), isTrue);
    });

    testWidgets('cancelling "Adjust photo" saves nothing', (tester) async {
      final photos = FakePhotoStore();
      await pumpTall(
        tester,
        userService: fakeUserService(photos: photos),
        tokenStorage: FakeTokenStorage()..savedToken = 't',
        photoPicker: (_) async => picked,
        photoAdjuster: (_, __) async => null,
      );

      await choose(tester, 'Take Photo');

      expect(photos.uploads, 0);
      expect(profileOf(tester).photoBytes, isNull);
    });

    testWidgets('"Adjust Photo" shows only with a photo, and re-frames the current one', (tester) async {
      final photos = FakePhotoStore();
      Uint8List? adjusted;
      await pumpTall(
        tester,
        userService: fakeUserService(photos: photos),
        tokenStorage: FakeTokenStorage()..savedToken = 't',
        photoAdjuster: (_, bytes) async {
          adjusted = bytes;
          return bytes;
        },
      );

      await tester.tap(find.byKey(const Key('profile-photo-badge')));
      await tester.pumpAndSettle();
      expect(find.text('Adjust Photo'), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      profileOf(tester).setProfilePhoto(picked);
      await tester.pump();
      await choose(tester, 'Adjust Photo');

      expect(adjusted, picked);
      expect(photos.uploads, 1);
    });

    testWidgets('upload fails: the old avatar stays and a message is shown', (tester) async {
      await pumpTall(
        tester,
        userService: failingUserService(statusCode: 400, message: 'Photo must be 2MB or smaller'),
        tokenStorage: FakeTokenStorage()..savedToken = 't',
        photoPicker: (_) async => picked,
      );

      await choose(tester, 'Take Photo');

      expect(find.text("Couldn't save your photo. Photo must be 2MB or smaller"), findsOneWidget);
      expect(profileOf(tester).photoBytes, isNull);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('cancelling the picker changes nothing', (tester) async {
      final photos = FakePhotoStore();
      await pumpTall(
        tester,
        userService: fakeUserService(photos: photos),
        tokenStorage: FakeTokenStorage()..savedToken = 't',
        photoPicker: (_) async => null,
      );

      await choose(tester, 'Take Photo');

      expect(photos.uploads, 0);
      expect(profileOf(tester).photoBytes, isNull);
    });

    testWidgets('"Remove Photo" shows only with a photo, and deletes it', (tester) async {
      final photos = FakePhotoStore();
      await pumpTall(
        tester,
        userService: fakeUserService(photos: photos),
        tokenStorage: FakeTokenStorage()..savedToken = 't',
      );

      await tester.tap(find.byKey(const Key('profile-photo-badge')));
      await tester.pumpAndSettle();
      expect(find.text('Remove Photo'), findsNothing);
      await tester.tapAt(const Offset(10, 10)); // close the sheet
      await tester.pumpAndSettle();

      profileOf(tester).setProfilePhoto(picked);
      await tester.pump();
      await choose(tester, 'Remove Photo');

      expect(photos.deletes, 1);
      expect(profileOf(tester).photoBytes, isNull);
    });
  });

  testWidgets('theme toggle flips the ProfileProvider dark-theme flag', (tester) async {
    await pumpTall(tester);

    final switchFinder = find.byType(SquashSwitch);
    expect(tester.widget<SquashSwitch>(switchFinder).value, isFalse);

    await tester.tap(switchFinder);
    await tester.pump();

    expect(tester.widget<SquashSwitch>(switchFinder).value, isTrue);
  });

  testWidgets('tapping Export Report opens the export screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.byKey(const Key('export-report-row')));
    await tester.pumpAndSettle();

    expect(find.text('PERIOD'), findsOneWidget);
    expect(find.text('Email to me'), findsOneWidget);
  });

  testWidgets('tapping Reminders navigates to the Reminders screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Reminders'));
    await tester.pumpAndSettle();

    expect(find.text('REMINDERS'), findsOneWidget);
  });

  testWidgets('tapping Account & Security navigates to that screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.text('Account & Security'));
    await tester.pumpAndSettle();

    expect(find.text('CURRENT EMAIL', skipOffstage: false), findsNothing); // sanity: not Change Email
    expect(find.text('Change Email'), findsOneWidget);
    expect(find.text('Change Password'), findsOneWidget);
  });

  testWidgets('edit-stats pencil navigates to Stats Edit screen', (tester) async {
    await pumpTall(tester);

    await tester.tap(find.byIcon(Icons.edit_rounded).first);
    await tester.pumpAndSettle();

    expect(find.text('Edit Stats'), findsOneWidget);
  });

  testWidgets('Delete Account requires confirmation before doing anything', (tester) async {
    final tokenStorage = FakeTokenStorage()..savedToken = 'test-token';
    await pumpTall(tester, tokenStorage: tokenStorage);

    await tester.tap(find.text('Delete Account'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'This action is permanent and cannot be undone. Are you sure you want to delete your account?',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(tokenStorage.savedToken, 'test-token'); // untouched
    expect(find.text('Delete Account'), findsOneWidget); // still on Profile
  });

  testWidgets(
    'confirming Delete Account calls the backend, clears the token, resets providers, and goes to Signup',
    (tester) async {
      final tokenStorage = FakeTokenStorage()..savedToken = 'test-token';
      await pumpTall(
        tester,
        userService: fakeUserService(delay: const Duration(milliseconds: 50)),
        tokenStorage: tokenStorage,
      );

      await tester.tap(find.text('Delete Account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pump(); // deletion starts

      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pumpAndSettle();

      expect(tokenStorage.savedToken, isNull);
      expect(find.text('Create an Account'), findsOneWidget); // Signup screen heading
      expect(find.text('Delete Account'), findsNothing);

      final context = tester.element(find.text('Create an Account'));
      expect(context.read<ProfileProvider>().profile.name, 'Scheeza'); // back to dummy default
    },
  );

  testWidgets(
    'a backend error on Delete Account shows a SnackBar and does not clear the token or navigate',
    (tester) async {
      final tokenStorage = FakeTokenStorage()..savedToken = 'test-token';
      await pumpTall(
        tester,
        userService: failingUserService(statusCode: 500, message: 'Something went wrong.'),
        tokenStorage: tokenStorage,
      );

      await tester.tap(find.text('Delete Account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Something went wrong.'), findsOneWidget);
      expect(tokenStorage.savedToken, 'test-token'); // untouched
      expect(find.text('Delete Account'), findsOneWidget); // still on Profile
    },
  );

  testWidgets('Sign Out requires confirmation, clears the token, then navigates to Login', (
    tester,
  ) async {
    final tokenStorage = FakeTokenStorage()..savedToken = 'test-token';
    await pumpTall(tester, tokenStorage: tokenStorage);
    final profile = tester.element(find.byType(ProfileScreen)).read<ProfileProvider>()
      ..setProfilePhoto(tinyPng);

    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();

    expect(find.text('Are you sure you want to sign out?'), findsOneWidget);
    // The dialog's Sign Out button is red, like Delete Account's.
    final confirmButton = tester.widget<TextButton>(
      find.ancestor(of: find.text('Sign Out').last, matching: find.byType(TextButton)),
    );
    expect(confirmButton.style!.foregroundColor!.resolve({}), AppColors.error);
    await tester.tap(find.text('Sign Out').last);
    await tester.pumpAndSettle();

    expect(tokenStorage.savedToken, isNull);
    expect(find.text('Welcome Back'), findsOneWidget); // Login screen heading
    // The next user's photo is fetched fresh, not this one's.
    expect(profile.photoBytes, isNull);
    expect(profile.photoFetched, isFalse);
  });

  testWidgets('cancelling Sign Out leaves the token untouched', (tester) async {
    final tokenStorage = FakeTokenStorage()..savedToken = 'test-token';
    await pumpTall(tester, tokenStorage: tokenStorage);

    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(tokenStorage.savedToken, 'test-token');
    expect(find.text('Sign Out'), findsOneWidget); // still on Profile
  });
}
