import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/analysis_result.dart';
import '../services/analyze_service.dart';
import '../services/auth_service.dart' show AuthException;
import '../theme/app_colors.dart';
import 'confirm_log_screen.dart';

/// Analyzing/loading step between Capture and Result — calls ml_service's
/// real `POST /analyze` while showing this UI (see CLAUDE.md's "Camera/Log
/// Flow -> ml_service Connect" section).
class AnalyzingScreen extends StatefulWidget {
  const AnalyzingScreen({super.key, required this.imageBytes, this.analyzeService});

  final Uint8List imageBytes;

  /// Injectable for tests — defaults to a real [AnalyzeService] in production.
  final AnalyzeService? analyzeService;

  @override
  State<AnalyzingScreen> createState() => _AnalyzingScreenState();
}

class _AnalyzingScreenState extends State<AnalyzingScreen> {
  late final AnalyzeService _analyzeService = widget.analyzeService ?? AnalyzeService();

  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _runAnalysis();
  }

  Future<void> _runAnalysis() async {
    setState(() => _errorMessage = null);

    try {
      final result = await _analyzeService.analyzeImage(widget.imageBytes);
      if (!mounted) return;

      // "other" (is_recognized: false): still go to Confirm & Log — that
      // screen shows a "couldn't recognize this" card with the manual dish
      // picker. Don't apply the confidence gate here (an "other" response
      // carries no confidence).
      if (result.isRecognized && result.confidence < minConfidenceForResult) {
        setState(() {
          _errorMessage =
              "Couldn't confidently identify a supported dish in this photo. "
              'Try a clearer, closer shot of the food.';
        });
        return;
      }

      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 350),
          pageBuilder: (_, animation, __) =>
              ConfirmLogScreen(imageBytes: widget.imageBytes, initialResult: result),
          transitionsBuilder: (_, animation, __, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.memory(widget.imageBytes, fit: BoxFit.cover),
          Container(color: Colors.black.withValues(alpha: 0.55)),
          Center(
            child: _errorMessage != null
                ? _AnalysisErrorCard(
                    message: _errorMessage!,
                    onRetry: _runAnalysis,
                    onBack: () => Navigator.of(context).pop(),
                  )
                : const _AnalyzingBadge(),
          ),
        ],
      ),
    );
  }
}

class _AnalyzingBadge extends StatelessWidget {
  const _AnalyzingBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white24),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.primary),
          ),
          SizedBox(width: 12),
          Text(
            'AI ANALYZING...',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 13,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _AnalysisErrorCard extends StatelessWidget {
  const _AnalysisErrorCard({required this.message, required this.onRetry, required this.onBack});

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 32),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline_rounded, color: AppColors.error, size: 32),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 20),
          Row(
            // MainAxisSize.min — the default .max, combined with the
            // ancestor Column(mainAxisSize: min) inside Center/Stack,
            // triggers a known Flutter-web bug ("BoxConstraints forces an
            // infinite width") once an ElevatedButton sits in this Row.
            // The card is already centered by its Center ancestor, so
            // this Row doesn't need to fill/center within extra width
            // itself — visually identical, just avoids the crash.
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton(
                onPressed: onBack,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white38),
                ),
                child: const Text('Back'),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: onRetry,
                // The app-wide ElevatedButtonTheme sets
                // `minimumSize: Size.fromHeight(52)` (full-width buttons
                // elsewhere) — that implies an infinite minimum width,
                // which crashes layout ("BoxConstraints forces an
                // infinite width") when the button sits side-by-side in
                // a Row instead of alone. Override with a finite minimum
                // size here.
                style: ElevatedButton.styleFrom(minimumSize: const Size(64, 44)),
                child: const Text('Retry'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
