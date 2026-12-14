import 'package:flutter/material.dart';

import '../config/app_info.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/support_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../widgets/auth_error_banner.dart';
import '../widgets/loading_button_child.dart';
import '../widgets/meal_type_chip.dart';

const supportMessageMinLength = 10;
const supportMessageMaxLength = 2000;

/// Help & Support -> Report a problem / Contact us. The backend emails the
/// message to the NutriX team, with the app version and phone type added.
class SupportMessageScreen extends StatefulWidget {
  const SupportMessageScreen({
    super.key,
    this.initialCategory = SupportCategory.problem,
    this.service,
    this.tokenStorage,
  });

  final SupportCategory initialCategory;
  final SupportService? service;
  final TokenStorage? tokenStorage;

  @override
  State<SupportMessageScreen> createState() => _SupportMessageScreenState();
}

class _SupportMessageScreenState extends State<SupportMessageScreen> {
  late SupportCategory _category = widget.initialCategory;
  final _controller = TextEditingController();
  bool _sending = false;
  String? _error;

  static const _hints = {
    SupportCategory.problem: 'What happened? What were you trying to do, and on which screen?',
    SupportCategory.question: 'What would you like to know?',
    SupportCategory.feedback: 'What do you like, or what could be better?',
  };

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.length < supportMessageMinLength) {
      setState(() => _error = 'Please write at least $supportMessageMinLength characters.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final token = await (widget.tokenStorage ?? SecureTokenStorage()).readToken();
      if (token == null) throw const AuthException('Please log in again.');
      final thanks = await (widget.service ?? SupportService()).send(
        token: token,
        category: _category,
        message: text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(thanks)));
      Navigator.of(context).pop();
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _category == SupportCategory.problem ? 'Report a Problem' : 'Contact Us';
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: _sending ? null : () => Navigator.of(context).pop(),
                    icon: Icon(Icons.arrow_back_rounded, color: AppColors.accentOf(context)),
                  ),
                  Expanded(
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.accentOf(context)),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Your message goes to the NutriX team. We reply to your account email.',
                style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondaryOf(context)),
              ),
              const SizedBox(height: 20),
              Text(
                'ABOUT',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: AppColors.textSecondaryOf(context),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final category in SupportCategory.values)
                    MealTypeChip(
                      key: Key('support-category-${category.apiValue}'),
                      label: category.label,
                      selected: _category == category,
                      onTap: _sending ? () {} : () => setState(() => _category = category),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              TextField(
                key: const Key('support-message'),
                controller: _controller,
                enabled: !_sending,
                minLines: 6,
                maxLines: 12,
                maxLength: supportMessageMaxLength,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(fontSize: 15, color: AppColors.textPrimaryOf(context)),
                decoration: InputDecoration(
                  hintText: _hints[_category],
                  hintStyle: TextStyle(color: AppColors.textMutedOf(context)),
                  filled: true,
                  fillColor: AppColors.surfaceOf(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'We also send the app version ($appVersionName) and your phone type, to help us find the problem.',
                style: TextStyle(fontSize: 12, height: 1.4, color: AppColors.textMutedOf(context)),
              ),
              const SizedBox(height: 16),
              AuthErrorBanner(message: _error),
              ElevatedButton(
                key: const Key('support-send'),
                onPressed: _sending || _controller.text.trim().isEmpty ? null : _send,
                child: LoadingButtonChild(isLoading: _sending, child: const Text('Send')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
