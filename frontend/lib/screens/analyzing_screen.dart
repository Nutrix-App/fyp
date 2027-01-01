import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/analysis_result.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import 'confirm_log_screen.dart';
import 'manual_log_screen.dart';

/// Analyzing/loading step between Capture and Result — calls the
/// Node-proxied `POST /api/meals/analyze` (JWT-protected + rate-limited)
/// while showing this UI, which forwards to ml_service's real
/// `POST /analyze` (see CLAUDE.md's "Camera/Log Flow -> ml_service
/// Connect" and "Node -> ml_service Proxy" sections).
///
/// Four end states, all handled on this screen (no navigation away except
/// on a usable result):
///  * **error** — non-food (422), server down, unreadable image. Shows a
///    message + [Log Manually] / [Retry], plus a top-right X to leave the
///    whole capture flow. [Retry] pops back to the camera screen (scan
///    frame) — not a re-analyze of the same photo.
///  * **out-of-scope** — the model returned `is_recognized: false`
///    ("other"). Same card style as the error state — a red-cross icon,
///    [Log Manually] / [Retry] (back to camera), and a top-right dismiss X.
///  * **uncertain** — the classifier picked a dish but flagged it
///    `low_confidence` (or it fell below [minConfidenceForResult]). Shows
///    the guess + its confidence + [Log Manually] / [Retry] (same
///    back-to-camera behaviour). Deliberately NOT a result screen: no
///    Confirm & Log, no editable weight/macros.
///  * otherwise navigates to [ConfirmLogScreen] (recognized dish).
class AnalyzingScreen extends StatefulWidget {
  const AnalyzingScreen({
    super.key,
    required this.imageBytes,
    this.mealService,
    this.tokenStorage,
    this.mealType,
  });

  final Uint8List imageBytes;

  /// Injectable for tests — default to real [MealService]/
  /// [SecureTokenStorage] in production (same pattern as
  /// [ConfirmLogScreen]).
  final MealService? mealService;
  final TokenStorage? tokenStorage;

  /// Meal-type key carried from the Home card that started this flow (null
  /// for the generic camera FAB) — forwarded to [ConfirmLogScreen].
  final String? mealType;

  @override
  State<AnalyzingScreen> createState() => _AnalyzingScreenState();
}

class _AnalyzingScreenState extends State<AnalyzingScreen> {
  late final MealService _mealService = widget.mealService ?? MealService();
  late final TokenStorage _tokenStorage = widget.tokenStorage ?? SecureTokenStorage();

  String? _errorMessage;
  AnalysisResult? _uncertainResult;
  bool _outOfScope = false;

  /// The "other" result, kept so a tapped suggestion can be turned into a
  /// dish result for Confirm & Log.
  AnalysisResult? _outOfScopeResult;

  @override
  void initState() {
    super.initState();
    _runAnalysis();
  }

  Future<void> _runAnalysis() async {
    setState(() {
      _errorMessage = null;
      _uncertainResult = null;
      _outOfScope = false;
      _outOfScopeResult = null;
    });

    try {
      final token = await _tokenStorage.readToken();
      if (token == null) {
        throw const AuthException('You need to be logged in to analyze a photo.');
      }
      final result = await _mealService.analyzePhoto(token: token, imageBytes: widget.imageBytes);
      if (!mounted) return;

      // "other" (is_recognized: false): the model says this isn't one of
      // the supported dishes. Stop here on the out-of-scope card (with
      // ml_service's likely dishes as one-tap buttons, when it sent any).
      if (!result.isRecognized) {
        setState(() {
          _outOfScope = true;
          _outOfScopeResult = result;
        });
        return;
      }

      // A `low_confidence` look-alike result (with `alternative_dish`) goes
      // on to Confirm & Log, which offers the alternative. Only a result
      // below the defensive floor stops on the "uncertain" card.
      if (result.confidence < minConfidenceForResult) {
        setState(() => _uncertainResult = result);
        return;
      }

      _goToConfirmLog(result);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    }
  }

  void _goToConfirmLog(AnalysisResult result, {bool manuallySelected = false}) {
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, animation, __) => ConfirmLogScreen(
          imageBytes: widget.imageBytes,
          initialResult: result,
          initialMealType: widget.mealType,
          initiallyManuallySelected: manuallySelected,
        ),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  /// A suggestion button on the out-of-scope card: continue to Confirm &
  /// Log with that dish (its medium portion, as for any manual pick).
  void _pickSuggestedDish(String dish) {
    final other = _outOfScopeResult;
    if (other == null) return;
    _goToConfirmLog(recalculateForDish(current: other, newDish: dish), manuallySelected: true);
  }

  /// Opens the manual meal-entry screen, carrying the meal-type context
  /// forward (same [ManualLogScreen] the bottom-nav "+" menu reaches).
  void _goToLogManually() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ManualLogScreen(
          mealType: widget.mealType,
          mealService: _mealService,
          tokenStorage: _tokenStorage,
        ),
      ),
    );
  }

  /// Leave the whole capture flow (Analyzing + the camera screen behind
  /// it) and go back to wherever it was launched from — same gesture as
  /// Confirm & Log's post-log exit.
  void _exitFlow() => Navigator.of(context).popUntil((route) => route.isFirst);

  /// "Retry" — pop back to the camera screen ([LogScreen]) that pushed
  /// this one, so the user sees the scan-frame UI and taps capture again
  /// themselves. Deliberately NOT a re-run of `analyzeImage` on the same
  /// bytes (that would just reproduce the same result), and NOT a jump
  /// straight into the file picker. A plain pop keeps the stack clean —
  /// this Analyzing route is only ever pushed from [LogScreen].
  void _backToCamera() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final showChrome = _errorMessage != null || _uncertainResult != null || _outOfScope;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.memory(widget.imageBytes, fit: BoxFit.cover),
          Container(color: Colors.black.withValues(alpha: 0.55)),
          // The card stays clear of the status bar and gesture bar.
          SafeArea(
            child: Center(
            child: _outOfScope
                ? _OutOfScopeCard(
                    suggestions: (_outOfScopeResult?.suggestions ?? const <String>[])
                        .where(dishDisplayNames.containsKey)
                        .toList(),
                    onSuggestionTap: _pickSuggestedDish,
                    onLogManually: _goToLogManually,
                    onRetry: _backToCamera,
                  )
                : _uncertainResult != null
                    ? _UncertainResultCard(
                        result: _uncertainResult!,
                        onRetry: _backToCamera,
                        onLogManually: _goToLogManually,
                      )
                    : _errorMessage != null
                        ? _AnalysisErrorCard(
                            message: _errorMessage!,
                            onRetry: _backToCamera,
                            onLogManually: _goToLogManually,
                          )
                        : const _AnalyzingBadge(),
            ),
          ),
          if (showChrome)
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: _CircleIconButton(
                    icon: Icons.close_rounded,
                    onTap: _exitFlow,
                    // The out-of-scope card's cross reads as a red "X" per
                    // its own icon+color; white everywhere else.
                    color: _outOfScope ? AppColors.error : Colors.white,
                  ),
                ),
              ),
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

/// Shared shell for the two non-loading states — a dark translucent card
/// centred over the dimmed photo.
class _OverlayCard extends StatelessWidget {
  const _OverlayCard({required this.children});

  final List<Widget> children;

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
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

/// "Log Manually" (left) + a primary action (right) — either "Retry"
/// ([onRetry]) or "Cancel" ([onCancel]). Exactly one of the two is passed.
/// Shared by the error / out-of-scope / uncertain cards.
class _OverlayActions extends StatelessWidget {
  const _OverlayActions({
    required this.onLogManually,
    this.onRetry,
    this.onCancel,
  }) : assert((onRetry == null) != (onCancel == null),
            'pass exactly one of onRetry / onCancel');

  final VoidCallback onLogManually;
  final VoidCallback? onRetry;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    return Row(
      // MainAxisSize.min — the default .max, inside the ancestor
      // Column(mainAxisSize: min) / Center, trips a known Flutter-web
      // layout assertion ("BoxConstraints forces an infinite width") once
      // an ElevatedButton sits in this Row. The card is already centred by
      // its Center ancestor, so this Row needn't fill extra width.
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        OutlinedButton(
          onPressed: onLogManually,
          style: OutlinedButton.styleFrom(overlayColor: Colors.transparent, 
            foregroundColor: Colors.white,
            side: const BorderSide(color: Colors.white38),
          ),
          child: const Text('Log Manually'),
        ),
        const SizedBox(width: 12),
        ElevatedButton(
          onPressed: onRetry ?? onCancel,
          // The app-wide ElevatedButtonTheme sets
          // `minimumSize: Size.fromHeight(52)`, i.e. an infinite minimum
          // width — that crashes layout when the button sits side-by-side
          // in a Row. Override with a finite minimum here.
          style: ElevatedButton.styleFrom(overlayColor: Colors.transparent, minimumSize: const Size(64, 44)),
          child: Text(onRetry != null ? 'Retry' : 'Cancel'),
        ),
      ],
    );
  }
}

class _AnalysisErrorCard extends StatelessWidget {
  const _AnalysisErrorCard({
    required this.message,
    required this.onRetry,
    required this.onLogManually,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onLogManually;

  @override
  Widget build(BuildContext context) {
    return _OverlayCard(
      children: [
        const Icon(Icons.error_outline_rounded, color: AppColors.error, size: 32),
        const SizedBox(height: 12),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
        ),
        const SizedBox(height: 20),
        _OverlayActions(onLogManually: onLogManually, onRetry: onRetry),
      ],
    );
  }
}

/// Shown when the model returned `is_recognized: false` ("other"). Same
/// card shell/actions as [_AnalysisErrorCard] (Log Manually + Retry, plus
/// the shared top-right dismiss X) — just its own red-cross icon and
/// message. When ml_service sent `suggestions` (the model was only unsure),
/// each likely dish is a one-tap button above the actions.
class _OutOfScopeCard extends StatelessWidget {
  const _OutOfScopeCard({
    required this.suggestions,
    required this.onSuggestionTap,
    required this.onLogManually,
    required this.onRetry,
  });

  final List<String> suggestions;
  final ValueChanged<String> onSuggestionTap;
  final VoidCallback onLogManually;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return _OverlayCard(
      children: [
        const Icon(Icons.cancel_rounded, color: AppColors.error, size: 32),
        const SizedBox(height: 12),
        const Text(
          "This isn't one of our supported dishes.",
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
        ),
        if (suggestions.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'Is it one of these?',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          for (final dish in suggestions)
            _SuggestionButton(
              label: dishDisplayNames[dish]!,
              onTap: () => onSuggestionTap(dish),
            ),
        ],
        const SizedBox(height: 20),
        _OverlayActions(onLogManually: onLogManually, onRetry: onRetry),
      ],
    );
  }
}

/// A likely-dish button on the out-of-scope card — the same outlined look
/// as "Log Manually", with a dish icon and an arrow.
class _SuggestionButton extends StatelessWidget {
  const _SuggestionButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(overlayColor: Colors.transparent, 
            foregroundColor: Colors.white,
            side: const BorderSide(color: Colors.white38),
            minimumSize: const Size(64, 44),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppColors.primaryOnDark.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.restaurant_menu_rounded,
                  size: 16,
                  color: AppColors.primaryOnDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const Icon(Icons.arrow_forward_rounded, size: 18, color: Colors.white70),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown when the classifier picked a dish but the prediction is
/// low-confidence — a decision point, not a result. No Confirm & Log, no
/// editable fields.
class _UncertainResultCard extends StatelessWidget {
  const _UncertainResultCard({
    required this.result,
    required this.onRetry,
    required this.onLogManually,
  });

  final AnalysisResult result;
  final VoidCallback onRetry;
  final VoidCallback onLogManually;

  @override
  Widget build(BuildContext context) {
    final dishName = dishDisplayName(result.dish);
    final confidence = result.confidence.round();

    return _OverlayCard(
      children: [
        const Icon(Icons.help_outline_rounded, color: AppColors.warning, size: 32),
        const SizedBox(height: 12),
        Text(
          'We think this might be "$dishName", but we\'re only $confidence% confident.',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          "This prediction isn't confident enough — it's best to retake a "
          'clearer photo, or log the food manually.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.4),
        ),
        const SizedBox(height: 20),
        _OverlayActions(onLogManually: onLogManually, onRetry: onRetry),
      ],
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({required this.icon, required this.onTap, this.color = Colors.white});

  final IconData icon;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.black38),
        child: Icon(icon, color: color, size: 20),
      ),
    );
  }
}
