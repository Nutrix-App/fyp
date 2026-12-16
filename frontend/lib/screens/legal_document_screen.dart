import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Generic reader for a static legal document (Terms & Conditions, Privacy
/// Policy) — one screen, parameterized by [title]/[body], instead of two
/// near-identical screens.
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
                child: Text(
                  body,
                  style: AppTextStyles.bodyOf(context).copyWith(
                    color: AppColors.textSecondaryOf(context),
                    height: 1.6,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// The Terms & Conditions and Privacy Policy shown in Profile and Account &
// Security. They describe what the app really does (checked against the code
// on 2026-12-15): what is stored, where data is sent, and what is never kept.
// When a feature changes how data is collected, stored or shared, update the
// text here and the "Last updated" date. Written by the team for the FYP; not
// reviewed by a lawyer.
const String termsAndConditionsText = '''
Last updated: 16 December 2026

These Terms & Conditions ("Terms") apply to the NutriX app. NutriX is a Final Year Project made by Abdullah Saeed, Scheeza Ahmad and Alyan Rasheed (Group S26CS044, UCP), supervised by Ihtasham ul Haq. In these Terms, "we" and "us" means the NutriX team, and "you" means the person using the app.

By creating an account or using NutriX, you agree to these Terms and to our Privacy Policy. If you do not agree, please do not use the app.

1. WHO CAN USE NUTRIX
NutriX is for people aged 18 and over. You must be 18 or older to create an account. You must give true information when you sign up and set up your profile.

2. YOUR ACCOUNT
- Keep your password private. You are responsible for what happens in your account.
- An account is for one person. Do not share it or use someone else's account.
- If you think someone else has used your account, change your password and contact us.

3. NOT MEDICAL ADVICE
NutriX helps you keep track of what you eat. It is not a doctor, dietitian or medical device, and nothing in the app is medical advice. This includes calorie goals, insights, NutriBot replies and workouts.
- Talk to a doctor or qualified dietitian before changing your diet if you are pregnant or breastfeeding, have diabetes, high or low blood pressure, kidney or heart problems, any other medical condition, or take medicines that are affected by food.
- If you are struggling with eating, weight or body image, please reach out to a health professional or someone you trust. Do not use NutriX to eat far less than your body needs.

4. FOOD RECOGNITION AND NUTRITION ESTIMATES
- From a photo, NutriX tries to recognise one of 46 Pakistani dishes and suggests a portion. The recognition can be wrong. Please check the dish and the portion before you log a meal, and change them if needed.
- Calories, protein, carbs and fat are estimates. They come from published food data, and the real amount in your food can be different.
- Foods you log manually, or by scanning a barcode, use information from a food list or from Open Food Facts, which may be incomplete or wrong.

5. NUTRIBOT
NutriBot is an AI assistant powered by Google Gemini. It answers using your logged meals and our food list, but AI can make mistakes. Check important information yourself, and do not rely on NutriBot for medical decisions. NutriBot can also add a meal to your log or change your profile (for example your weight), but only after you confirm. It works out the calories from our food list, so check the food and amount before you say yes.

6. EXERCISE
Workouts in NutriX are general home exercises without equipment. They are not made for your health condition. Warm up, stop if you feel pain, dizziness or shortness of breath, and ask a doctor before starting if you have an injury or a medical condition. You exercise at your own risk.

7. REMINDERS AND NOTIFICATIONS
Meal and workout reminders and the birthday wish depend on your phone's settings. Your phone may delay or block them (for example to save battery), so do not depend on them for anything important, such as taking medicine.

8. ACCEPTABLE USE
Do not:
- upload anything unlawful, offensive or that you have no right to share;
- try to break, overload or get around the security of the app or its servers;
- send spam or abusive messages through Help & Support or NutriBot;
- copy, sell or reuse the app or its data for commercial purposes.

9. YOUR CONTENT
Your meals, photos, messages and profile stay yours. You allow us to process them only to run the app for you, as explained in the Privacy Policy.

10. OTHER SERVICES
NutriX uses services from other companies, such as Google Sign-In, Google Gemini, MongoDB Atlas and Open Food Facts. Their own terms and policies also apply when you use those parts of the app.

11. A STUDENT PROJECT
NutriX is a university project. We try to keep it working and accurate, but it is provided "as is", without any guarantee that it will always be available, error-free or accurate. We may change, pause or stop the app or any feature at any time.

12. LIMITATION OF LIABILITY
As far as the law allows, the NutriX team is not responsible for any loss, injury or harm that comes from using the app, from its estimates or advice, or from the app not being available.

13. ENDING YOUR USE
You can stop using NutriX and delete your account at any time from Profile > Delete Account. We may suspend or remove an account that breaks these Terms.

14. CHANGES TO THESE TERMS
We may update these Terms. The date at the top shows the latest version. If you keep using NutriX after a change, you accept the updated Terms.

15. GOVERNING LAW
These Terms are governed by the laws of Pakistan.

16. CONTACT US
Questions about these Terms? Use Profile > Help & Support, or email nutrixapp.fyp@gmail.com.
''';

const String privacyPolicyText = '''
Last updated: 16 December 2026

This Privacy Policy explains what information NutriX collects, why, where it goes, and the choices you have. NutriX is a Final Year Project by Abdullah Saeed, Scheeza Ahmad and Alyan Rasheed (Group S26CS044, UCP). "We" means the NutriX team.

1. WHAT WE COLLECT
Account
- Your name, email address and password. Your password is stored only as a secure hash (bcrypt), so we never see it.
- If you sign in with Google, Google shares your name, email address and Google account ID with us.

Profile
- Date of birth, gender, height, weight, target weight, activity level and goal, and the calorie goal and macro goals worked out from them (or your own custom calorie goal).
- Your choices: units (cm or ft/in, kg or lb), meal and workout reminders and their times, and notification settings.
- A profile photo, only if you add one.

What you log and do
- Meals you log: dish or food name, portion, grams, calories, protein, carbs, fat, meal type, the time you logged it, and whether you used a photo or logged it manually.
- Your NutriBot conversations. Meals you confirm in a chat are saved in your meal log like any other meal.
- Your exercise progress: the 30-day plan, exercises you swapped, how hard you found it, and the workouts you finished (date, minutes and estimated calories).
- Messages you send us through Help & Support, together with the app version and your phone type (for example Android).

2. MEAL PHOTOS ARE NOT STORED
A meal photo is sent to our server only to find the dish and estimate the portion. It is kept in memory while it is analysed and then discarded. It is never saved, and only the meal you choose to log is kept.

3. HOW WE USE YOUR INFORMATION
- To run your account and keep you signed in.
- To work out your BMI, calorie goal and macro goals.
- To show your dashboard, history, insights and exercise plans.
- To answer you in NutriBot.
- To send your meal and workout reminders and birthday wish (scheduled on your phone).
- To email you password reset codes, and diet reports when you ask for them.
- To reply to your Help & Support messages and fix problems.
We do not sell your data, and there are no ads in NutriX.

4. WHO RECEIVES YOUR INFORMATION
We share information only with the services NutriX needs to work:
- MongoDB Atlas: stores the NutriX database (your account, profile, meals, chats, exercise progress, reminders and profile photo).
- Google Sign-In: only if you choose to sign in with Google.
- Google Gemini: when you use NutriBot, your message, the recent conversation and the information it needs from your account (such as summaries of your logged meals, or foods from our food list) are sent to Google to write the reply. Google handles this under its own Gemini API terms. On Google's free tier, Google may use it to improve its products and people at Google may review it, so please do not type sensitive personal information into NutriBot.
- Gmail (Google): sends the emails described above, and delivers Help & Support messages to the NutriX team inbox (nutrixapp.fyp@gmail.com).
- Open Food Facts: when you scan a barcode, your phone sends only the barcode number to Open Food Facts to look up the product. No account information is sent.
We may also share information if the law requires it.

5. WHAT IS KEPT ON YOUR PHONE
- Your login token, in your phone's secure storage.
- Small settings: dark or light theme, your last katori or plate choice for each dish, and saved barcode results so the same product loads faster.
- Scheduled reminder and birthday notifications.
Signing out removes the login token and cancels NutriX notifications on that phone.

6. PERMISSIONS
- Camera: to take meal photos, scan barcodes and take a profile photo.
- Photos: only when you choose a photo from your gallery.
- Notifications: for meal and workout reminders and the birthday wish. You can turn these off in Profile > Notifications or in your phone settings.
NutriX asks for each permission only when you use the feature that needs it.

7. HOW LONG WE KEEP IT
We keep your information while your account exists. When you delete your account, we delete your account and profile, meals, NutriBot conversations, exercise progress, reminders and profile photo from our database. Emails already sent (such as reports in your inbox, or your Help & Support messages in the NutriX team inbox) are not deleted automatically. Ask us if you want your support messages removed.

8. YOUR CHOICES AND RIGHTS
- See and correct your information in Profile and Edit Stats.
- Get a PDF of your profile, goals and logged meals with Export Report (last 7 days, 30 days or 12 months).
- Remove your profile photo at any time.
- Turn notifications off in Profile > Notifications.
- Delete your account and its data in Profile > Delete Account.
For anything else, email nutrixapp.fyp@gmail.com.

9. SECURITY
Passwords are hashed and never stored in plain text. Your data can only be reached with your login, and repeated login attempts are limited. No system is completely secure, so please use a strong password that you do not use anywhere else.

10. CHILDREN
NutriX is for people aged 18 and over, and we do not knowingly collect information from anyone under 18. If you think someone under 18 has created an account or given us information, contact us and we will delete it.

11. CHANGES TO THIS POLICY
If we change how NutriX uses your information, we will update this policy and the date at the top.

12. CONTACT US
Questions about your privacy? Use Profile > Help & Support, or email nutrixapp.fyp@gmail.com.
''';
