import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../providers/profile_provider.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/report_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../widgets/auth_error_banner.dart';
import '../widgets/loading_button_child.dart';
import '../widgets/selection_card.dart';

/// Hands a downloaded report to the phone (share menu: save to Files/Drive,
/// WhatsApp, Gmail...). Tests pass a fake.
typedef ReportSaver = Future<void> Function(ReportFile file);

Future<void> shareReportFile(ReportFile file) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(file.bytes, mimeType: 'application/pdf', name: file.fileName)],
      fileNameOverrides: [file.fileName],
      subject: 'NutriX diet report',
      title: 'Save or share your NutriX report',
    ),
  );
}

/// Account & Security -> "Export Report": a PDF of the user's profile and what
/// they ate over the last 7 days / 30 days / 12 months, downloaded or emailed
/// to the account's address. Month and year need that much meal history
/// (counted from the first logged meal) — the backend says so with a 422,
/// shown in the error banner.
class ExportReportScreen extends StatefulWidget {
  const ExportReportScreen({super.key, this.reportService, this.tokenStorage, this.saver});

  final ReportService? reportService;
  final TokenStorage? tokenStorage;
  final ReportSaver? saver;

  @override
  State<ExportReportScreen> createState() => _ExportReportScreenState();
}

enum _Action { download, email }

class _ExportReportScreenState extends State<ExportReportScreen> {
  late final ReportService _service = widget.reportService ?? ReportService();
  late final TokenStorage _tokens = widget.tokenStorage ?? SecureTokenStorage();

  ReportPeriod _period = ReportPeriod.week;
  _Action? _busy;
  String? _error;

  static const _periodIcons = {
    ReportPeriod.week: Icons.view_week_rounded,
    ReportPeriod.month: Icons.calendar_month_rounded,
    ReportPeriod.year: Icons.event_note_rounded,
  };

  Future<String> _token() async {
    final token = await _tokens.readToken();
    if (token == null) throw const AuthException('Please log in again.');
    return token;
  }

  Future<void> _run(_Action action) async {
    setState(() {
      _busy = action;
      _error = null;
    });
    try {
      final token = await _token();
      if (action == _Action.download) {
        final file = await _service.downloadReport(token: token, period: _period);
        await (widget.saver ?? shareReportFile)(file);
      } else {
        final email = await _service.emailReport(token: token, period: _period);
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: const Color(0xFF16A34A),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              content: Row(
                children: [
                  const Icon(Icons.mark_email_read_rounded, color: Colors.white),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Report sent to $email',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          );
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not open the report on this device. Try Email instead.');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = context.watch<ProfileProvider>().profile.email;
    final busy = _busy != null;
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
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.arrow_back_rounded, color: AppColors.accentOf(context)),
                  ),
                  Expanded(
                    child: Text(
                      'Export Report',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.accentOf(context)),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'A PDF of your diet: your profile and goals, then what you ate, day by day and meal by meal.',
                style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondaryOf(context)),
              ),
              const SizedBox(height: 20),
              _label(context, 'PERIOD'),
              const SizedBox(height: 10),
              for (final period in ReportPeriod.values) ...[
                SelectionCard(
                  icon: _periodIcons[period]!,
                  title: period.label,
                  subtitle: period.hint,
                  selected: _period == period,
                  onTap: busy
                      ? () {}
                      : () => setState(() {
                          _period = period;
                          _error = null;
                        }),
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 10),
              _label(context, "WHAT'S INSIDE"),
              const SizedBox(height: 10),
              const _Inside(),
              const SizedBox(height: 20),
              AuthErrorBanner(message: _error),
              ElevatedButton(
                key: const Key('download-report'),
                onPressed: busy ? null : () => _run(_Action.download),
                child: LoadingButtonChild(
                  isLoading: _busy == _Action.download,
                  child: const _ButtonLabel(icon: Icons.download_rounded, text: 'Download PDF'),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  key: const Key('email-report'),
                  onPressed: busy ? null : () => _run(_Action.email),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    foregroundColor: AppColors.accentOf(context),
                    side: BorderSide(color: AppColors.accentOf(context)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: LoadingButtonChild(
                    isLoading: _busy == _Action.email,
                    color: AppColors.accentOf(context),
                    child: const _ButtonLabel(icon: Icons.email_outlined, text: 'Email to me'),
                  ),
                ),
              ),
              if (email.isNotEmpty) ...[
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    'Sent to $email',
                    style: TextStyle(fontSize: 12.5, color: AppColors.textMutedOf(context)),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(BuildContext context, String text) => Text(
    text,
    style: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.5,
      color: AppColors.textSecondaryOf(context),
    ),
  );
}

class _ButtonLabel extends StatelessWidget {
  const _ButtonLabel({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [Icon(icon, size: 20), const SizedBox(width: 8), Text(text)],
  );
}

class _Inside extends StatelessWidget {
  const _Inside();

  static const _items = [
    (Icons.person_outline_rounded, 'Name, age, gender, height, weight, target weight'),
    (Icons.monitor_weight_outlined, 'BMI, activity level, goal and daily calorie/macro goals'),
    (Icons.insights_rounded, 'Totals and daily averages, days over your calorie goal'),
    (Icons.restaurant_rounded, 'Most eaten foods and every meal with calories and macros'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.cardOf(context), borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          for (final (icon, text) in _items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Icon(icon, size: 18, color: AppColors.accentOf(context)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(text, style: TextStyle(fontSize: 13.5, color: AppColors.textPrimaryOf(context))),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
