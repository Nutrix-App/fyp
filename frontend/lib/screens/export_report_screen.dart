import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:provider/provider.dart';

import '../providers/profile_provider.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/report_saving/save_report.dart';
import '../services/report_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../widgets/auth_error_banner.dart';
import '../widgets/loading_button_child.dart';
import '../widgets/progress_download_button.dart';
import '../widgets/selection_card.dart';

/// Saves a downloaded report on the phone, straight into its files (no share
/// menu). Tests pass a fake.
typedef ReportSaver = Future<SavedReport> Function(ReportFile file);

Future<SavedReport> saveReportFile(ReportFile file) => saveReportBytes(file.bytes, file.fileName);

/// Account & Security -> "Export Report": a PDF of the user's profile and what
/// they ate over the last 7 days / 30 days / 12 months, saved into the phone's
/// files (Downloads) or emailed to the account's address. A meal history
/// shorter than the period still gives a report: the backend's note about it
/// is shown above the buttons.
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

  /// The Download button's own look: a filling bar, then a tick.
  DownloadButtonState _download = DownloadButtonState.idle;
  double _downloadProgress = 0;

  /// The backend's note when the meal history is shorter than the period.
  String? _notice;

  void _showSaved(String message, IconData icon) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF16A34A),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          content: Row(
            children: [
              Icon(icon, color: Colors.white),
              const SizedBox(width: 10),
              Expanded(
                child: Text(message, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      );
  }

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
    var saved = false;
    setState(() {
      _busy = action;
      _error = null;
      _notice = null;
      if (action == _Action.download) {
        _download = DownloadButtonState.working;
        _downloadProgress = 0;
      }
    });
    try {
      final token = await _token();
      if (action == _Action.download) {
        final file = await _service.downloadReport(
          token: token,
          period: _period,
          // Leave the last bit of the bar for saving the file.
          onProgress: (p) {
            if (mounted) setState(() => _downloadProgress = p * 0.94);
          },
        );
        if (mounted) setState(() => _notice = file.notice);
        final place = await (widget.saver ?? saveReportFile)(file);
        if (!mounted) return;
        saved = true;
        setState(() => _download = DownloadButtonState.done);
        _showSaved('Report saved in ${place.place}', Icons.download_done_rounded);
      } else {
        final emailed = await _service.emailReport(token: token, period: _period);
        if (!mounted) return;
        setState(() => _notice = emailed.notice);
        _showSaved('Report sent to ${emailed.email}', Icons.mark_email_read_rounded);
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on PlatformException catch (e) {
      if (mounted) {
        setState(
          () => _error = e.code == 'permission_denied'
              ? 'Allow storage access to save the report, or use Email instead.'
              : 'Could not save the report on this phone. Try Email instead.',
        );
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not save the report on this phone. Try Email instead.');
    } finally {
      if (mounted) {
        setState(() {
          _busy = null;
          if (!saved) _download = DownloadButtonState.idle;
        });
      }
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
                          _notice = null;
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
              if (_notice != null) _NoticeBanner(text: _notice!),
              ProgressDownloadButton(
                key: const Key('download-report'),
                label: 'Download PDF',
                icon: Icons.download_rounded,
                workingLabel: 'Preparing PDF',
                doneLabel: 'Saved',
                state: _download,
                progress: _downloadProgress,
                onPressed: busy || _download != DownloadButtonState.idle ? null : () => _run(_Action.download),
                onFinished: () {
                  if (mounted) setState(() => _download = DownloadButtonState.idle);
                },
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

/// "Your meal history starts ... so this report covers those N days": the
/// report was still made, so this is a heads-up, not an error.
class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      key: const Key('report-notice'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: dark ? const Color(0x33F5A623) : const Color(0xFFFEF3E2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 20, color: dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: dark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
              ),
            ),
          ),
        ],
      ),
    );
  }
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
