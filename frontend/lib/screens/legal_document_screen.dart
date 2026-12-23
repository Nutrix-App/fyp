import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Reader for a static document (Terms & Conditions, Privacy Policy,
/// Credits): one screen, parameterized by [title]/[body].
///
/// [body] uses a few simple marks, so the documents read like a professional
/// app's: `## ` a numbered section heading, a line that is only `**...**` a
/// small heading, `> ` the summary box, `- ` a bullet, `1. ` a numbered item,
/// and `**bold**` inside a line. A line with no mark is a paragraph, so plain
/// text (Credits) shows as it is.
class LegalDocumentScreen extends StatelessWidget {
  const LegalDocumentScreen({super.key, required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 20, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimaryOf(context)),
                  ),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimaryOf(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [for (final block in parseLegalBlocks(body)) _LegalBlockView(block: block)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kinds of block in a legal document.
enum LegalBlockKind { heading, subheading, summary, bullet, numbered, paragraph }

class LegalBlock {
  const LegalBlock(this.kind, this.text, {this.number});
  final LegalBlockKind kind;
  final String text;

  /// For a numbered item: its number.
  final int? number;
}

/// Splits [body] into blocks (see [LegalDocumentScreen] for the marks).
/// Consecutive plain lines join into one paragraph; an empty line ends it.
List<LegalBlock> parseLegalBlocks(String body) {
  final blocks = <LegalBlock>[];
  final paragraph = <String>[];
  void flush() {
    if (paragraph.isNotEmpty) {
      blocks.add(LegalBlock(LegalBlockKind.paragraph, paragraph.join(' ')));
      paragraph.clear();
    }
  }

  final numbered = RegExp(r'^(\d+)\.\s+(.*)$');
  final subheading = RegExp(r'^\*\*([^*]+)\*\*$');
  for (final raw in body.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) {
      flush();
      continue;
    }
    if (line.startsWith('## ')) {
      flush();
      blocks.add(LegalBlock(LegalBlockKind.heading, line.substring(3)));
    } else if (line.startsWith('> ')) {
      flush();
      blocks.add(LegalBlock(LegalBlockKind.summary, line.substring(2)));
    } else if (line.startsWith('- ')) {
      flush();
      blocks.add(LegalBlock(LegalBlockKind.bullet, line.substring(2)));
    } else if (numbered.hasMatch(line)) {
      flush();
      final m = numbered.firstMatch(line)!;
      blocks.add(LegalBlock(LegalBlockKind.numbered, m.group(2)!, number: int.parse(m.group(1)!)));
    } else if (subheading.hasMatch(line)) {
      flush();
      blocks.add(LegalBlock(LegalBlockKind.subheading, subheading.firstMatch(line)!.group(1)!));
    } else {
      paragraph.add(line);
    }
  }
  flush();
  return blocks;
}

/// [text] with its `**bold**` parts in bold.
List<TextSpan> _spans(String text, TextStyle bold) {
  final parts = text.split('**');
  return [
    for (var i = 0; i < parts.length; i++)
      if (parts[i].isNotEmpty) TextSpan(text: parts[i], style: i.isOdd ? bold : null),
  ];
}

class _LegalBlockView extends StatelessWidget {
  const _LegalBlockView({required this.block});
  final LegalBlock block;

  @override
  Widget build(BuildContext context) {
    final body = AppTextStyles.bodyOf(context).copyWith(
      color: AppColors.textSecondaryOf(context),
      fontSize: 14.5,
      height: 1.6,
    );
    final bold = TextStyle(fontWeight: FontWeight.w700, color: AppColors.textPrimaryOf(context));
    Widget rich(String text, {TextStyle? style}) => Text.rich(TextSpan(style: style ?? body, children: _spans(text, bold)));

    switch (block.kind) {
      case LegalBlockKind.heading:
        return Padding(
          padding: const EdgeInsets.only(top: 22, bottom: 8),
          child: Text(
            block.text,
            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: AppColors.textPrimaryOf(context)),
          ),
        );
      case LegalBlockKind.subheading:
        return Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: Text(
            block.text,
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: AppColors.textPrimaryOf(context)),
          ),
        );
      case LegalBlockKind.summary:
        final accent = AppColors.accentOf(context);
        return Container(
          key: const Key('legal-summary'),
          width: double.infinity,
          margin: const EdgeInsets.only(top: 6, bottom: 10),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(14),
          ),
          child: rich(block.text, style: body.copyWith(color: AppColors.textPrimaryOf(context))),
        );
      case LegalBlockKind.bullet:
      case LegalBlockKind.numbered:
        return Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 22,
                child: block.kind == LegalBlockKind.bullet
                    ? Padding(
                        padding: const EdgeInsets.only(top: 9),
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(color: AppColors.accentOf(context), shape: BoxShape.circle),
                        ),
                      )
                    : Text('${block.number}.', style: body.copyWith(fontWeight: FontWeight.w700)),
              ),
              Expanded(child: rich(block.text)),
            ],
          ),
        );
      case LegalBlockKind.paragraph:
        return Padding(padding: const EdgeInsets.only(bottom: 10), child: rich(block.text));
    }
  }
}

// The Terms & Conditions and Privacy Policy shown in Profile and Account &
// Security, approved by the team on 23 December 2026. They describe what the
// app really does: what is stored, where data is sent, and what is never kept.
// When a feature changes how data is collected, stored or shared, update the
// text here and the "Last updated" date. Written by the team for the FYP; not
// reviewed by a lawyer.
const String termsAndConditionsText = '''
Effective date: 23 December 2026 · Last updated: 23 December 2026

> **Summary.** NutriX helps adults track what they eat and exercise at home. Calorie and nutrition figures are estimates, and nothing in the app is medical advice. You must be 18 or older, keep your account secure and use the app lawfully. You can delete your account at any time. The full terms follow.

These Terms & Conditions (the "Terms") govern your access to and use of the NutriX mobile and web application (the "App"). NutriX is a Final Year Project developed by Abdullah Saeed, Scheeza Ahmad and Alyan Rasheed (Group S26CS044, University of Central Punjab) under the supervision of Ihtasham ul Haq. In these Terms, "we", "us" and "our" refer to the NutriX team, and "you" refers to the person using the App.

## 1. Acceptance of These Terms
By creating an account or using the App, you agree to be bound by these Terms and by our Privacy Policy. If you do not agree, you must not use the App.

## 2. Eligibility
The App is intended only for individuals aged 18 years or older. By creating an account, you confirm that you are at least 18 and that the information you provide is accurate and complete.

## 3. Your Account
1. You are responsible for keeping your password confidential and for all activity that takes place under your account.
2. Each account is personal to one individual. You may not share your account or use another person's account.
3. If you suspect unauthorised use of your account, change your password immediately and contact us.

## 4. Health Disclaimer
**The App is not a medical service.** NutriX is a nutrition-tracking and general-wellness tool. It is not a doctor, dietitian or medical device, and no content in the App constitutes medical, nutritional or fitness advice. This includes calorie and macro goals, insights, NutriBot responses and workout plans.
- Consult a doctor or qualified dietitian before changing your diet if you are pregnant or breastfeeding, have diabetes, high or low blood pressure, kidney or heart disease, any other medical condition, or take medication affected by food.
- If you are struggling with eating, weight or body image, please seek help from a qualified health professional. The App must not be used to restrict food intake below your body's needs.

## 5. Food Recognition and Nutrition Estimates
1. The App uses a machine-learning model to recognise 46 Pakistani dishes from a photo and to suggest a portion size. Recognition may be inaccurate; you should review the dish and portion before logging a meal.
2. Calories, protein, carbohydrates and fat are estimates based on published food composition data. Actual values may differ.
3. Foods logged manually or by barcode use information from our food list or from Open Food Facts, which may be incomplete or inaccurate.

## 6. NutriBot (AI Assistant)
NutriBot is an artificial-intelligence assistant powered by Google Gemini. It responds using your logged meals and our food list, but AI-generated responses may be incorrect or incomplete. You should verify important information independently and must not rely on NutriBot for medical decisions. NutriBot may add a meal to your log or update your profile (for example, your weight) only after you confirm the change.

## 7. Exercise Programme
The workouts in the App are general bodyweight exercises that require no equipment and are not tailored to any medical condition. Warm up before exercising, stop immediately if you feel pain, dizziness or shortness of breath, and consult a doctor before starting if you have an injury or health condition. You exercise at your own risk.

## 8. Reminders and Notifications
Meal reminders, workout reminders and birthday notifications depend on your device's settings and may be delayed or blocked by your operating system. Do not rely on them for anything important, such as taking medication.

## 9. Reports You Download
The Export Report feature creates a PDF of your profile and logged meals. A downloaded report is saved on your device (the Downloads folder on Android, the Files app on iPhone, or your browser's downloads on the web), and an emailed report is sent to your account's email address. Once a report is on your device or in your inbox, you are responsible for keeping it secure.

## 10. Acceptable Use
You agree not to:
- upload content that is unlawful, offensive or that you do not have the right to share;
- attempt to disrupt, overload or bypass the security of the App or its servers;
- send spam or abusive messages through Help & Support or NutriBot;
- copy, sell or reuse the App or its data for commercial purposes.

## 11. Your Content
You retain ownership of the meals, photos, messages and profile information you provide ("Your Content"). You grant us permission to process Your Content solely to provide the App to you, as described in our Privacy Policy.

## 12. Intellectual Property
The App, its design and the content created by the NutriX team, including the exercise animations, belong to the NutriX team. Third-party content, such as data from Open Food Facts and open-source software, is used under its own licence.

## 13. Third-Party Services
The App relies on third-party services, including Google Sign-In, Google Gemini, MongoDB Atlas and Open Food Facts. Your use of those features is also subject to the terms and policies of those providers.

## 14. Availability and Changes to the App
NutriX is a university project. We make reasonable efforts to keep the App available and accurate, but we may modify, suspend or discontinue the App or any feature at any time without notice.

## 15. Disclaimer of Warranties
The App is provided on an "as is" and "as available" basis, without warranties of any kind, express or implied, including any warranty that it will be uninterrupted, error-free or accurate.

## 16. Limitation of Liability
To the fullest extent permitted by law, the NutriX team shall not be liable for any loss, injury or damage arising from your use of, or inability to use, the App, including reliance on its estimates or content.

## 17. Suspension and Termination
You may stop using the App and delete your account at any time from Profile > Delete Account. We may suspend or terminate any account that breaches these Terms.

## 18. Changes to These Terms
We may update these Terms from time to time. The "Last updated" date above shows the current version. Your continued use of the App after a change means you accept the updated Terms.

## 19. Governing Law
These Terms are governed by the laws of the Islamic Republic of Pakistan.

## 20. Contact Us
If you have any questions about these Terms, please contact us through Profile > Help & Support or at nutrixapp.fyp@gmail.com.
''';

const String privacyPolicyText = '''
Effective date: 23 December 2026 · Last updated: 23 December 2026

> **At a glance.** We collect only what NutriX needs to work. We do not sell your data and we show no ads. Meal photos are analysed and then discarded, never stored. You can export your data and delete your account at any time.

This Privacy Policy explains what personal information the NutriX application (the "App") collects, how we use it, with whom we share it and the choices available to you. The App is a Final Year Project developed by Abdullah Saeed, Scheeza Ahmad and Alyan Rasheed (Group S26CS044, University of Central Punjab). "We", "us" and "our" refer to the NutriX team.

## 1. Information We Collect
**Account information**
- Your name, email address and password. Passwords are stored only as a secure one-way hash (bcrypt); we never see or store your actual password.
- If you sign in with Google, Google shares your name, email address and Google account identifier with us.

**Profile information**
- Date of birth, gender, height, weight, target weight, activity level and goal, together with the calorie and macro goals calculated from them (or a custom calorie goal you set).
- Your preferences: measurement units, meal and workout reminders and their times, and notification settings.
- A profile photo, if you choose to add one.

**Information you create while using the App**
- Meals you log: the dish or food name, portion, weight, calories, protein, carbohydrates, fat, meal type, time logged and whether it was logged by photo or manually.
- Your NutriBot conversations. Meals you confirm in a conversation are saved to your meal log.
- Your exercise progress: your 30-day plan, exercises you swap, your effort ratings and completed workouts (date, minutes and estimated calories).
- Messages you send through Help & Support, along with the App version and your device type (for example, Android).

## 2. Meal Photos
When you scan a meal, the photo is sent to our server solely to identify the dish and estimate the portion. It is held in memory during analysis and then discarded. **Meal photos are never stored**; only the meal you choose to log is saved.

## 3. How We Use Your Information
We use your information to:
- create and maintain your account and keep you signed in;
- calculate your BMI and your calorie and macro goals;
- display your dashboard, history, insights and exercise plan;
- generate NutriBot responses;
- schedule meal reminders, workout reminders and birthday notifications on your device;
- send password-reset codes and, when you request them, diet reports by email;
- respond to Help & Support messages and fix problems.

We do not sell your personal information, and the App contains no advertising.

## 4. How We Share Information
We share information only with the service providers the App needs in order to work:
- **MongoDB Atlas** hosts the NutriX database: your account, profile, meals, conversations, exercise progress, reminders and profile photo.
- **Google Sign-In**, only if you choose to sign in with Google: your Google name, email and account identifier.
- **Google Gemini** writes NutriBot responses: your message, the recent conversation and the account data needed to answer (such as meal summaries).
- **Gmail (Google)** sends emails and delivers support messages: your email address, reset codes, requested reports and support messages.
- **Open Food Facts** looks up scanned barcodes: the barcode number only.

We may also disclose information where required by law.

## 5. Artificial Intelligence Processing
When you use NutriBot, the information described above is processed by Google under its Gemini API terms. On Google's free tier, Google may use this information to improve its products, and it may be reviewed by people at Google. Please do not share sensitive personal information with NutriBot.

## 6. Information Stored on Your Device
- Your sign-in token, kept in your device's secure storage.
- Your theme choice, your last katori or plate choice for each dish, recently picked foods in Manual Log and saved barcode results.
- Scheduled reminder and birthday notifications.
- Diet reports you download, saved in your device's Downloads folder (Android), Files app (iPhone) or browser downloads (web). Reports stay on your device until you delete them.

Signing out removes your sign-in token and recently picked foods, and cancels NutriX notifications on that device.

## 7. Device Permissions
The App requests each permission only when you use a feature that needs it:
- **Camera:** to photograph meals, scan barcodes and take a profile photo.
- **Photos:** only when you choose an image from your gallery.
- **Microphone:** only when you tap the mic in NutriBot. Your phone's own speech service turns your words into text, and the App receives only the text you choose to send.
- **Notifications:** for reminders and the birthday notification. You can turn these off in Profile > Notifications or in your device settings.
- **Storage (Android 9 and older only):** to save a downloaded report to your Downloads folder.

## 8. Data Retention and Deletion
We keep your information for as long as your account exists. When you delete your account, we permanently delete your account, profile, meals, NutriBot conversations, exercise progress, reminders and profile photo from our database. Emails already sent, such as reports in your inbox or your Help & Support messages, are not deleted automatically; contact us if you would like your support messages removed.

## 9. Your Rights and Choices
- **Access and correction:** view and edit your information in Profile and Edit Stats.
- **Export:** download or email a PDF of your profile, goals and logged meals with Export Report.
- **Profile photo:** remove it at any time.
- **Notifications:** turn them off in Profile > Notifications.
- **Deletion:** delete your account and its data in Profile > Delete Account.

For any other request, contact us at nutrixapp.fyp@gmail.com.

## 10. Data Security
Passwords are hashed and never stored in plain text, access to your data requires your sign-in, and repeated sign-in attempts are limited. No system is completely secure, so we recommend a strong password that you do not use elsewhere.

## 11. International Data Transfers
Our service providers may store or process your information on servers outside Pakistan. By using the App, you understand that your information may be transferred to those locations.

## 12. Children's Privacy
The App is intended only for individuals aged 18 or older. We do not knowingly collect information from anyone under 18. If you believe a person under 18 has created an account, please contact us and we will delete it.

## 13. Changes to This Policy
We may update this Privacy Policy when the way the App uses information changes. The "Last updated" date above shows the current version.

## 14. Contact Us
If you have any questions about this Privacy Policy, please contact us through Profile > Help & Support or at nutrixapp.fyp@gmail.com.
''';
