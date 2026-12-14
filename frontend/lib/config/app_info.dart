/// Facts about the app shown in Profile and Help & Support.
library;

/// Must match `version:` in pubspec.yaml (a test checks this).
const appVersion = '1.0.0+1';

/// "1.0.0" — the part users see.
String get appVersionName => appVersion.split('+').first;

const supportEmail = 'nutrixapp.fyp@gmail.com';

const fypGroup = 'Group S26CS044, UCP';

const fypTeam = ['Abdullah Saeed', 'Scheeza Ahmad', 'Alyan Rasheed'];

const fypSupervisor = 'Ihtasham ul Haq';
