import 'package:flutter/material.dart';

import '../screens/legal_document_screen.dart';
import '../theme/app_colors.dart';

void _openLegal(BuildContext context, String title, String body) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => LegalDocumentScreen(title: title, body: body)),
  );
}

Widget _link(BuildContext context, String label, String body) => GestureDetector(
  onTap: () => _openLegal(context, label, body),
  child: Text(
    label,
    style: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: AppColors.accentOf(context),
      decoration: TextDecoration.underline,
      decorationColor: AppColors.accentOf(context),
    ),
  ),
);

/// Signup's "I agree to the Terms & Conditions and Privacy Policy" checkbox.
/// The account is created (by email or Google) only once it is ticked; both
/// names open the documents.
class TermsAgreement extends StatelessWidget {
  const TermsAgreement({super.key, required this.value, required this.onChanged, this.showError = false});

  final bool value;
  final ValueChanged<bool> onChanged;

  /// The user tried to sign up without ticking it.
  final bool showError;

  @override
  Widget build(BuildContext context) {
    final text = TextStyle(fontSize: 13, color: AppColors.textSecondaryOf(context));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 32,
              height: 32,
              child: Checkbox(
                key: const Key('terms-agree'),
                value: value,
                onChanged: (v) => onChanged(v ?? false),
                activeColor: AppColors.accentOf(context),
                side: BorderSide(color: showError ? AppColors.error : AppColors.borderOf(context), width: 1.6),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  GestureDetector(onTap: () => onChanged(!value), child: Text('I agree to the ', style: text)),
                  _link(context, 'Terms & Conditions', termsAndConditionsText),
                  Text(' and ', style: text),
                  _link(context, 'Privacy Policy', privacyPolicyText),
                ],
              ),
            ),
          ],
        ),
        if (showError)
          Padding(
            padding: const EdgeInsets.only(left: 38, top: 2),
            child: Text(
              'Please accept the Terms & Conditions and Privacy Policy to continue.',
              key: const Key('terms-agree-error'),
              style: const TextStyle(fontSize: 12, color: AppColors.error),
            ),
          ),
      ],
    );
  }
}

/// Login's line under the Google button: signing in with Google can create an
/// account, so the same documents are named there.
class TermsNotice extends StatelessWidget {
  const TermsNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final text = TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context));
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('By continuing, you agree to our ', style: text),
        _link(context, 'Terms & Conditions', termsAndConditionsText),
        Text(' and ', style: text),
        _link(context, 'Privacy Policy', privacyPolicyText),
        Text('.', style: text),
      ],
    );
  }
}
