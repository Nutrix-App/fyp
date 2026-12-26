import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_info.dart';
import '../services/support_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../widgets/settings_row.dart';
import '../data/credits.dart';
import 'legal_document_screen.dart';
import 'support_message_screen.dart';
import '../widgets/page_header.dart';

/// Questions people ask most, answered from how the app works today.
const helpFaq = <(String, String)>[
  (
    'How does scanning a photo work?',
    'Take a clear photo of one dish. NutriX recognises 46 Pakistani dishes, '
        'suggests a portion (pieces, a katori or plate, or spoons), and you confirm '
        'or change it before tapping Confirm & Log.',
  ),
  (
    'My dish was not recognised. What can I do?',
    'If it is not one of the 46 dishes, tap Log Manually and search our list of '
        'about 2,500 foods in English or Roman Urdu.',
  ),
  (
    'How accurate are the calories?',
    'They are estimates. Nutrition values come from published food data, and the '
        'portion from a photo is only a suggestion — change it if it looks wrong. '
        'NutriX is not medical advice.',
  ),
  (
    'How is my daily calorie goal worked out?',
    'From your height, weight, age, gender, activity level and goal. To use your own '
        'number, go to Profile, tap the edit icon on Current Stats and choose Custom.',
  ),
  (
    'Why didn\'t a reminder ring?',
    'Check that Profile > Notifications is on, that the reminder itself is on, and that '
        'your phone allows notifications from NutriX. Android can deliver a reminder a '
        'few minutes late to save battery.',
  ),
  (
    'Are my meal photos saved?',
    'No. A photo is used only to find the dish and the portion, then discarded. Only the '
        'logged meal (dish, portion, calories and macros) is saved.',
  ),
  (
    'How do I change cm/ft or kg/lb?',
    'Profile > Units. Your numbers stay the same; only how they are shown changes.',
  ),
  (
    'Can NutriBot log my meals?',
    'Yes. Type something like "add 2 gulab jamun to lunch" or "200 grams daal for dinner". '
        'NutriBot shows the food, grams and calories, and saves it only after you say yes. '
        'For foods outside the 46 photo dishes, give the amount in grams.',
  ),
  (
    'How does the workout plan work?',
    'The Exercise tab shows today\'s workout from your 30-day plan, chosen from your age, '
        'BMI, activity level and goal. Swap an exercise with the arrows button. After a workout, '
        'say if it was too easy or too hard and the next days change. All exercises are in the Exercise Library.',
  ),
  (
    'How do I delete my account?',
    'Profile > Delete Account. This removes your meals, chats, reminders, exercise '
        'progress and profile photo, and cannot be undone.',
  ),
];

/// Profile -> Help & Support: FAQ, contact, report a problem, about.
class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key, this.supportService, this.tokenStorage});

  final SupportService? supportService;
  final TokenStorage? tokenStorage;

  void _openForm(BuildContext context, SupportCategory category) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            SupportMessageScreen(initialCategory: category, service: supportService, tokenStorage: tokenStorage),
      ),
    );
  }

  Future<void> _copyEmail(BuildContext context) async {
    await Clipboard.setData(const ClipboardData(text: supportEmail));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Email address copied.')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PageHeader(title: 'Help & Support'),
              const SizedBox(height: 16),
              _label(context, 'GET IN TOUCH'),
              const SizedBox(height: 10),
              _Card(
                children: [
                  SettingsRow(
                    key: const Key('report-problem-row'),
                    icon: Icons.bug_report_outlined,
                    title: 'Report a problem',
                    subtitle: 'Something not working? Tell us what happened',
                    trailing: const SettingsChevron(),
                    onTap: () => _openForm(context, SupportCategory.problem),
                  ),
                  Divider(height: 1, color: AppColors.borderOf(context)),
                  SettingsRow(
                    key: const Key('contact-us-row'),
                    icon: Icons.mail_outline_rounded,
                    title: 'Contact us',
                    subtitle: 'Ask a question or send feedback',
                    trailing: const SettingsChevron(),
                    onTap: () => _openForm(context, SupportCategory.question),
                  ),
                  Divider(height: 1, color: AppColors.borderOf(context)),
                  SettingsRow(
                    key: const Key('support-email-row'),
                    icon: Icons.alternate_email_rounded,
                    title: supportEmail,
                    subtitle: 'Or write to us yourself — tap to copy',
                    trailing: Icon(Icons.copy_rounded, size: 18, color: AppColors.textMutedOf(context)),
                    onTap: () => _copyEmail(context),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _label(context, 'FREQUENTLY ASKED QUESTIONS'),
              const SizedBox(height: 10),
              _Card(
                padding: EdgeInsets.zero,
                children: [
                  for (final (i, (question, answer)) in helpFaq.indexed) ...[
                    if (i > 0) Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.borderOf(context)),
                    Theme(
                      // No extra lines above/below an open answer.
                      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        expandedAlignment: Alignment.centerLeft,
                        iconColor: AppColors.accentOf(context),
                        collapsedIconColor: AppColors.textMutedOf(context),
                        title: Text(
                          question,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimaryOf(context),
                          ),
                        ),
                        children: [
                          Text(
                            answer,
                            style: TextStyle(fontSize: 13.5, height: 1.45, color: AppColors.textSecondaryOf(context)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 20),
              _label(context, 'ABOUT'),
              const SizedBox(height: 10),
              _Card(
                children: [
                  SettingsRow(
                    icon: Icons.info_outline_rounded,
                    title: 'NutriX',
                    subtitle: 'Version $appVersionName',
                  ),
                  Divider(height: 1, color: AppColors.borderOf(context)),
                  SettingsRow(
                    key: const Key('credits-row'),
                    icon: Icons.brush_outlined,
                    title: 'Credits',
                    subtitle: 'Data sources and exercise animations',
                    trailing: const SettingsChevron(),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const LegalDocumentScreen(title: 'Credits', body: creditsText),
                      ),
                    ),
                  ),
                  Divider(height: 1, color: AppColors.borderOf(context)),
                  // The packages the app is built from (MIT, BSD, Apache...)
                  // ask that their licence notices go with the app. Flutter
                  // collects them all; this shows them.
                  SettingsRow(
                    key: const Key('licenses-row'),
                    icon: Icons.description_outlined,
                    title: 'Open-source licenses',
                    subtitle: 'Software NutriX is built with',
                    trailing: const SettingsChevron(),
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: 'NutriX',
                      applicationVersion: appVersionName,
                      applicationLegalese: '© 2026 NutriX team · $fypGroup',
                    ),
                  ),
                  Divider(height: 1, color: AppColors.borderOf(context)),
                  const SettingsRow(
                    icon: Icons.school_outlined,
                    title: 'Final Year Project',
                    subtitle: fypGroup,
                  ),
                  Divider(height: 1, color: AppColors.borderOf(context)),
                  SettingsRow(
                    key: const Key('fyp-team-row'),
                    icon: Icons.groups_outlined,
                    title: 'Team',
                    subtitle: fypTeam.join('\n'),
                  ),
                  Divider(height: 1, color: AppColors.borderOf(context)),
                  const SettingsRow(
                    key: Key('fyp-supervisor-row'),
                    icon: Icons.person_outline_rounded,
                    title: 'Supervisor',
                    subtitle: fypSupervisor,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _label(BuildContext context, String text) => Text(
    text,
    style: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.5,
      color: AppColors.textSecondaryOf(context),
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.children, this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 4)});

  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.cardOf(context),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Column(children: children),
    );
  }
}
