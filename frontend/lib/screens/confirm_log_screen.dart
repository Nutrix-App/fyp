import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/analysis_result.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/plate_size.dart';
import '../widgets/auth_error_banner.dart';
import '../widgets/loading_button_child.dart';
import '../widgets/meal_type_chip.dart';
import '../widgets/plate_size_editor.dart';

/// Post-analysis confirm/edit screen — design/confirm and log.png.
/// Loaded with a dummy AnalysisResult shaped exactly like ml_service's
/// POST /analyze response — the real /analyze call still isn't wired
/// into the app (that's separate, not-yet-started work; see CLAUDE.md).
/// "Confirm & Log" itself IS wired to the real backend (POST
/// /api/meals), so whatever AnalysisResult this screen currently holds
/// (dummy or, once /analyze is wired, real) gets persisted.
class ConfirmLogScreen extends StatefulWidget {
  const ConfirmLogScreen({
    super.key,
    this.initialResult,
    this.imageBytes,
    this.initialMealType,
    this.mealService,
    this.tokenStorage,
  });

  /// Defaults to the dummy Chicken Biryani result if not provided (e.g.
  /// when opened directly for preview/testing purposes).
  final AnalysisResult? initialResult;

  /// Meal-type key ('breakfast' | 'lunch' | 'dinner' | 'snack') to
  /// pre-select the "Meal Type" chips with — set when the capture flow
  /// was started from a specific Home "Today's Meals" card. Falls back to
  /// [_defaultMealType] (the generic camera-FAB case). An unrecognized
  /// value is ignored.
  final String? initialMealType;

  /// The photo captured on the previous (real) capture step, if any.
  /// Falls back to a placeholder banner when null.
  final Uint8List? imageBytes;

  /// Injectable for tests — defaults to real [MealService]/
  /// [SecureTokenStorage] in production.
  final MealService? mealService;
  final TokenStorage? tokenStorage;

  @override
  State<ConfirmLogScreen> createState() => _ConfirmLogScreenState();
}

/// Selected when the flow was started from the generic camera FAB rather
/// than a specific Home meal card (unchanged historic behaviour).
const _defaultMealType = 'dinner';

class _ConfirmLogScreenState extends State<ConfirmLogScreen> {
  late AnalysisResult _result;
  late String _mealType;
  bool _isManuallyCorrected = false;
  bool _isWeightManuallyAdjusted = false;
  bool _isLoading = false;
  String? _errorMessage;

  late final MealService _mealService = widget.mealService ?? MealService();
  late final TokenStorage _tokenStorage = widget.tokenStorage ?? SecureTokenStorage();

  @override
  void initState() {
    super.initState();
    _result = widget.initialResult ?? dummyAnalysisResult;
    // Pre-select the meal type from the Home card that started this flow;
    // ignore anything that isn't one of the four known keys.
    _mealType = kMealTypeLabels.containsKey(widget.initialMealType)
        ? widget.initialMealType!
        : _defaultMealType;
  }

  Future<void> _pickDish() async {
    final searchController = TextEditingController();
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          final query = searchController.text.trim().toLowerCase();
          final matches = dishDisplayNames.entries
              .where((entry) => entry.value.toLowerCase().contains(query))
              .toList();

          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Not right? Change dish', style: AppTextStyles.heading),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: TextField(
                      controller: searchController,
                      autofocus: true,
                      onChanged: (_) => setSheetState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search dishes...',
                        prefixIcon: Icon(Icons.search_rounded, color: AppColors.textMutedOf(context)),
                        filled: true,
                        fillColor: AppColors.surfaceOf(context),
                        contentPadding: const EdgeInsets.symmetric(vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.45,
                    ),
                    child: matches.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'No dishes match "${searchController.text}"',
                              style: AppTextStyles.body,
                            ),
                          )
                        : ListView(
                            shrinkWrap: true,
                            children: [
                              for (final entry in matches)
                                ListTile(
                                  title: Text(entry.value),
                                  trailing: entry.key == _result.dish
                                      ? const Icon(Icons.check_rounded, color: AppColors.primary)
                                      : null,
                                  onTap: () => Navigator.of(context).pop(entry.key),
                                ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          );
        },
      ),
    );

    // For an unrecognized ("other") result, _result.dish is "other" — any
    // real pick is a change worth applying.
    if (selected != null && selected != _result.dish) {
      setState(() {
        _result = recalculateForDish(current: _result, newDish: selected);
        _isManuallyCorrected = true;
        // The new dish comes with its own AI-determined weight (or the
        // medium-serving fallback for an unrecognized-photo pick) — any
        // earlier weight edit no longer applies.
        _isWeightManuallyAdjusted = false;
      });
    }
  }

  /// A Small/Medium/Large chip was tapped — snap the weight to that tier's
  /// grams for the current dish. Mirrors Manual Log's `_selectSize()`.
  void _onPlateSizeSelected(String size) {
    final tiers = dishReferenceData[_result.dish];
    if (tiers == null) return;
    final grams = gramsForPlateSize(
      size: size,
      smallG: tiers.smallPortionG.round(),
      mediumG: tiers.mediumPortionG.round(),
      largeG: tiers.largePortionG.round(),
    );
    setState(() {
      _result = recalculateForWeight(
        current: _result,
        newWeightGrams: grams.toDouble(),
        newPortionSize: size,
      );
      _isWeightManuallyAdjusted = true;
    });
  }

  /// The grams field (or a +/- stepper tap) produced a new value. Keeps the
  /// number, but re-classifies the plate size against this dish's real
  /// small/medium/large tiers — auto-switching the selector and flashing a
  /// hint when the typed weight matches a different size (or blows past
  /// Large). Mirrors Manual Log's `_editGrams()`.
  void _onGramsEdited(int grams) {
    final tiers = dishReferenceData[_result.dish];
    if (tiers == null) return;
    final fit = plateFitForGrams(
      smallG: tiers.smallPortionG.round(),
      mediumG: tiers.mediumPortionG.round(),
      largeG: tiers.largePortionG.round(),
      grams: grams,
    );
    setState(() {
      var newSize = _result.portionSize;
      if (fit == PlateFit.exceedsLarge) {
        newSize = 'large'; // clamp the selector, but honour the grams
        _showPortionHint('This exceeds our Large portion size');
      } else if (fit.name != _result.portionSize) {
        newSize = fit.name;
        _showPortionHint('This looks like a ${plateSizeLabels[fit.name]} portion');
      }
      _result = recalculateForWeight(
        current: _result,
        newWeightGrams: grams.toDouble(),
        newPortionSize: newSize,
      );
      _isWeightManuallyAdjusted = true;
    });
  }

  void _showPortionHint(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  Future<void> _confirmAndLog() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final token = await _tokenStorage.readToken();
      if (token == null) {
        throw const AuthException('Please log in again.');
      }

      final displayName = dishDisplayNames[_result.dish] ?? _result.dish;

      await _mealService.logMeal(
        token: token,
        dishName: displayName,
        portionSize: _result.portionSize,
        estimatedGrams: _result.weightGrams,
        calories: _result.calories,
        protein: _result.protein,
        carbs: _result.carbs,
        fats: _result.fats,
        confidence: _result.confidence,
        foodRatio: _result.foodRatio,
        plateDetected: _result.plateDetected,
        mealType: _mealType,
        isManuallyAdjusted: _isManuallyCorrected || _isWeightManuallyAdjusted,
      );
      if (!mounted) return;

      // Back to Home (skips the Log/Analyzing screens still on the
      // stack) — HomeScreen's RouteAware.didPopNext() picks up from
      // here and refetches, so the new meal and updated totals show up
      // without needing an app restart.
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final recognized = _result.isRecognized;
    final displayName = recognized
        ? (dishDisplayNames[_result.dish] ?? _result.dish)
        : 'Yeh khana pehchana nahi ja saka';
    final showLowConfidenceWarning =
        recognized &&
        !_isManuallyCorrected &&
        (_result.lowConfidence || _result.confidence < lowConfidenceThreshold);

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      body: Column(
        children: [
          SizedBox(
            height: 200,
            child: Stack(
              children: [
                if (widget.imageBytes != null)
                  Positioned.fill(
                    child: Image.memory(widget.imageBytes!, fit: BoxFit.cover),
                  )
                else
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [AppColors.primaryLight, Color(0xFFDCEEE4)],
                      ),
                    ),
                    child: const Center(
                      child: Icon(Icons.restaurant_rounded, color: AppColors.primary, size: 64),
                    ),
                  ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: _RoundIconButton(
                      icon: Icons.arrow_back_rounded,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Transform.translate(
              // Less upward overlap than before (was -20) — the card now
              // starts a little lower, giving the page a bit more
              // breathing room right under the photo instead of crowding
              // straight into it.
              offset: const Offset(0, -8),
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: AppColors.cardOf(context),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(displayName, style: AppTextStyles.heading),
                                if (recognized) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    _isManuallyCorrected
                                        ? 'Manually selected'
                                        : '${_result.confidence.round()}% Match',
                                    style: const TextStyle(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          _RoundIconButton(
                            icon: Icons.edit_rounded,
                            small: true,
                            onTap: _pickDish,
                          ),
                        ],
                      ),
                      if (!recognized) ...[
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.warning.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.help_outline_rounded, color: AppColors.warning, size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _result.message ??
                                      "Yeh khana humari supported 10 dishes mein se nahi hai. "
                                          "Weight aur calories estimate nahi ki ja sakti. Agar yeh "
                                          "kisi supported dish se milti-julti hai, to neeche se "
                                          "manually select kar lein.",
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimaryOf(context),
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _pickDish,
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.edit_rounded, size: 20),
                                SizedBox(width: 8),
                                Text('Select Dish Manually'),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (recognized) ...[
                      if (showLowConfidenceWarning) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.warning.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.info_outline_rounded, color: AppColors.warning, size: 18),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  "Yeh prediction kam-confident hai — agar dish galat lage to "
                                  "'Edit' button se sahi dish select kar lein.",
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimaryOf(context),
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      Text(
                        'MEAL TYPE',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondaryOf(context),
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final entry in kMealTypeLabels.entries)
                            MealTypeChip(
                              label: entry.value,
                              selected: _mealType == entry.key,
                              onTap: () => setState(() => _mealType = entry.key),
                            ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Estimated Weight',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (dishReferenceData[_result.dish] != null)
                        PlateSizeEditor(
                          grams: _result.weightGrams.round(),
                          selectedSize: _result.portionSize,
                          onSizeSelected: _onPlateSizeSelected,
                          onGramsEdited: _onGramsEdited,
                        )
                      else
                        Text(
                          '${_result.weightGrams.round()}g',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      const SizedBox(height: 24),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(
                          children: [
                            const Text(
                              'Total Nutrients Estimated',
                              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                            ),
                            const SizedBox(height: 4),
                            // Read-only — calories are always derived from
                            // grams (Estimated Weight above), never
                            // directly editable, so this number can never
                            // drift out of sync with the weight/macros.
                            Text(
                              '${_result.calories.round()} kcal',
                              style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                _MacroLabel(label: 'PROTEIN', value: '${_result.protein.round()}g'),
                                _MacroLabel(label: 'CARBS', value: '${_result.carbs.round()}g'),
                                _MacroLabel(label: 'FATS', value: '${_result.fats.round()}g'),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      AuthErrorBanner(message: _errorMessage),
                      ElevatedButton(
                        onPressed: _isLoading ? null : _confirmAndLog,
                        child: LoadingButtonChild(
                          isLoading: _isLoading,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: const [
                              Icon(Icons.check_circle_outline_rounded, size: 20),
                              SizedBox(width: 8),
                              Text('Confirm & Log'),
                            ],
                          ),
                        ),
                      ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({required this.icon, required this.onTap, this.small = false});

  final IconData icon;
  final VoidCallback onTap;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final size = small ? 30.0 : 40.0;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.background,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 8),
          ],
        ),
        child: Icon(icon, color: AppColors.textPrimary, size: small ? 16 : 20),
      ),
    );
  }
}

class _MacroLabel extends StatelessWidget {
  const _MacroLabel({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted, letterSpacing: 0.3),
        ),
      ],
    );
  }
}
