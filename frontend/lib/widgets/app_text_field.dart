import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

/// Shared styled input: label above a filled, borderless rounded field.
/// Reused across auth/setup screens so every form looks consistent.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    this.label,
    required this.hint,
    required this.controller,
    this.obscureText = false,
    this.keyboardType,
    this.inputFormatters,
    this.validator,
    this.suffixIcon,
    this.textInputAction = TextInputAction.next,
    this.autovalidateMode = AutovalidateMode.onUnfocus,
    this.onChanged,
    this.autofocus = false,
    this.readOnly = false,
    this.onTap,
    this.prefixIcon,
    this.bordered = false,
  });

  final String? label;
  final String hint;
  final TextEditingController controller;
  final bool obscureText;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String?)? validator;
  final Widget? suffixIcon;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onChanged;
  final bool autofocus;

  /// For a field filled by a picker (e.g. date of birth): no keyboard,
  /// [onTap] opens the picker.
  final bool readOnly;
  final VoidCallback? onTap;

  /// Optional icon at the start of the field (Login/Signup).
  final IconData? prefixIcon;

  /// A thin border around the field when it isn't focused (Login/Signup card).
  final bool bordered;

  /// Defaults to validating when the field loses focus (blur), not on every
  /// keystroke — showing "Enter a valid email" mid-typing is noisy/wrong.
  /// This is Flutter's built-in blur-validation mode, set per-field
  /// (deliberately not on the wrapping Form) — Form-level autovalidateMode
  /// re-validates every registered field on every keystroke anywhere in the
  /// form, which shows errors on untouched fields too. Explicit submit
  /// (Form.validate()) is unaffected and still shows every field's error
  /// immediately, regardless of this mode.
  final AutovalidateMode autovalidateMode;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) ...[
          Text(
            label!,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimaryOf(context),
            ),
          ),
          const SizedBox(height: 8),
        ],
        TextFormField(
          controller: controller,
          obscureText: obscureText,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          textInputAction: textInputAction,
          validator: validator,
          autovalidateMode: autovalidateMode,
          onChanged: onChanged,
          autofocus: autofocus,
          readOnly: readOnly,
          onTap: onTap,
          style: TextStyle(fontSize: 15, color: AppColors.textPrimaryOf(context)),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: AppColors.textMutedOf(context), fontSize: 15),
            filled: true,
            fillColor: Theme.of(context).brightness == Brightness.dark
                ? AppColors.darkCardElevated
                : AppColors.surface,
            prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, size: 19, color: AppColors.textMutedOf(context)),
            suffixIcon: suffixIcon,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: bordered ? BorderSide(color: AppColors.borderOf(context)) : BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: AppColors.accentOf(context), width: 1.5),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.error, width: 1),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.error, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}
