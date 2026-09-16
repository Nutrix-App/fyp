import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/dummy_food_data.dart';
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

/// One extra food item added via "+ Add More Food" — either scanned
/// (camera → [MealService.analyzePhoto]) or picked manually from
/// [dummyFoods]. Kept as a small, uniform local shape (rather than reusing
/// [AnalysisResult]/[CartLine] directly) so the "Additional Items" list and
/// the log-loop in [_ConfirmLogScreenState._confirmAndLog] don't need to
/// branch on where an item came from.
class _ExtraFoodItem {
  const _ExtraFoodItem({
    required this.dishName,
    required this.portionSize,
    required this.grams,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fats,
    required this.isManuallyAdjusted,
    this.confidence,
    this.foodRatio,
    this.plateDetected,
  });

  factory _ExtraFoodItem.fromCartLine(CartLine line) => _ExtraFoodItem(
    dishName: line.food.name,
    portionSize: line.size,
    grams: line.grams.toDouble(),
    calories: line.calories.toDouble(),
    protein: line.proteinG,
    carbs: line.carbsG,
    fats: line.fatsG,
    isManuallyAdjusted: true,
  );

  factory _ExtraFoodItem.fromAnalysisResult(AnalysisResult result) => _ExtraFoodItem(
    dishName: dishDisplayNames[result.dish] ?? result.dish,
    portionSize: result.portionSize,
    grams: result.weightGrams,
    calories: result.calories,
    protein: result.protein,
    carbs: result.carbs,
    fats: result.fats,
    confidence: result.confidence,
    foodRatio: result.foodRatio,
    plateDetected: result.plateDetected,
    isManuallyAdjusted: false,
  );

  final String dishName;
  final String portionSize;
  final double grams;
  final double calories;
  final double protein;
  final double carbs;
  final double fats;
  final double? confidence;
  final double? foodRatio;
  final bool? plateDetected;
  final bool isManuallyAdjusted;
}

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

  /// Extra items added via "+ Add More Food" (Section: multi-item logging
  /// from the same Confirm & Log screen) — logged as their own
  /// `POST /api/meals` calls alongside the primary [_result] item, since
  /// `MealLog` is a single-dish-per-document schema (no backend change
  /// needed to support this).
  final List<_ExtraFoodItem> _extraItems = [];
  bool _isAddingFood = false;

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

  /// "+ Add More Food" — opens a choice sheet (Scan Food / Log Manually),
  /// same two options as the bottom-nav "+" FAB's `showLogChoiceSheet`, but
  /// scoped to *this* meal: whatever's picked gets appended to
  /// [_extraItems] instead of starting a whole new capture flow.
  Future<void> _addMoreFood() async {
    final choice = await showModalBottomSheet<_AddFoodChoice>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Add more food', style: AppTextStyles.heading),
              ),
            ),
            _AddFoodChoiceTile(
              icon: Icons.photo_camera_rounded,
              title: 'Scan Food (Photo)',
              subtitle: 'Take or pick a photo and let AI identify it',
              onTap: () => Navigator.pop(context, _AddFoodChoice.scan),
            ),
            _AddFoodChoiceTile(
              icon: Icons.edit_rounded,
              title: 'Log Manually',
              subtitle: 'Search a dish and add it yourself',
              onTap: () => Navigator.pop(context, _AddFoodChoice.manual),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (!mounted || choice == null) return;
    if (choice == _AddFoodChoice.scan) {
      await _scanMoreFood();
    } else {
      await _manualAddFood();
    }
  }

  Future<void> _scanMoreFood() async {
    final picker = ImagePicker();
    XFile? file;
    try {
      file = await picker.pickImage(source: ImageSource.camera, imageQuality: 85);
    } catch (e) {
      if (!mounted) return;
      _showSnack('Could not open camera: $e');
      return;
    }
    if (file == null || !mounted) return; // user cancelled

    final bytes = await file.readAsBytes();
    if (!mounted) return;

    setState(() => _isAddingFood = true);
    try {
      final token = await _tokenStorage.readToken();
      if (token == null) {
        throw const AuthException('Please log in again.');
      }
      final result = await _mealService.analyzePhoto(token: token, imageBytes: bytes);
      if (!mounted) return;

      if (!result.isRecognized) {
        _showSnack("Yeh khana pehchana nahi gaya — isay 'Log Manually' se add kar lein.");
        return;
      }
      setState(() => _extraItems.add(_ExtraFoodItem.fromAnalysisResult(result)));
    } on AuthException catch (e) {
      if (!mounted) return;
      _showSnack(e.message);
    } finally {
      if (mounted) setState(() => _isAddingFood = false);
    }
  }

  Future<void> _manualAddFood() async {
    final searchController = TextEditingController();
    final selected = await showModalBottomSheet<DummyFood>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          final query = searchController.text.trim().toLowerCase();
          final matches = dummyFoods
              .where((food) => food.name.toLowerCase().contains(query))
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
                      child: Text('Add Food Manually', style: AppTextStyles.heading),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: TextField(
                      controller: searchController,
                      autofocus: true,
                      onChanged: (_) => setSheetState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search food...',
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
                              for (final food in matches)
                                ListTile(
                                  leading: Text(food.emoji, style: const TextStyle(fontSize: 22)),
                                  title: Text(food.name),
                                  subtitle: Text(
                                    '${food.caloriesForGrams(food.mediumG)} kcal / ${food.portionUnit}',
                                  ),
                                  onTap: () => Navigator.of(context).pop(food),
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

    if (selected != null && mounted) {
      setState(() => _extraItems.add(_ExtraFoodItem.fromCartLine(CartLine(selected))));
    }
  }

  void _removeExtraItem(int index) => setState(() => _extraItems.removeAt(index));

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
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

      // Each extra item is its own MealLog document (same mealType) —
      // MealLog is single-dish-per-document, so a multi-item meal is
      // modeled as several documents logged together rather than one.
      for (final item in _extraItems) {
        await _mealService.logMeal(
          token: token,
          dishName: item.dishName,
          portionSize: item.portionSize,
          estimatedGrams: item.grams,
          calories: item.calories,
          protein: item.protein,
          carbs: item.carbs,
          fats: item.fats,
          confidence: item.confidence,
          foodRatio: item.foodRatio,
          plateDetected: item.plateDetected,
          mealType: _mealType,
          isManuallyAdjusted: item.isManuallyAdjusted,
        );
      }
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
        : "We couldn't recognize this dish";
    final showLowConfidenceWarning =
        recognized &&
        !_isManuallyCorrected &&
        (_result.lowConfidence || _result.confidence < lowConfidenceThreshold);
    // Once the AI is confident enough (>= lowConfidenceThreshold), manual
    // dish-correction is no longer offered — a high-confidence prediction
    // shouldn't invite second-guessing. Still shown for genuinely
    // unrecognized results (its own "Select Dish Manually" flow) and for a
    // low-confidence result, and stays available after a manual correction
    // in case the user wants to correct it again.
    final showEditDish =
        !recognized || _isManuallyCorrected || _result.confidence < lowConfidenceThreshold;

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
                          if (showEditDish)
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
                                      "This isn't one of our 10 supported dishes. Weight and "
                                          "calories can't be estimated. If it's similar to a "
                                          "supported dish, select it manually below.",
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
                                  "This prediction has low confidence — if the dish looks wrong, "
                                  "use the 'Edit' button to pick the right one.",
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
                      if (_extraItems.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        Text(
                          'ADDITIONAL ITEMS',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondaryOf(context),
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        for (var i = 0; i < _extraItems.length; i++)
                          _ExtraItemTile(
                            item: _extraItems[i],
                            onRemove: () => _removeExtraItem(i),
                          ),
                      ],
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _isAddingFood ? null : _addMoreFood,
                        icon: _isAddingFood
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.add_rounded, size: 20),
                        label: Text(_isAddingFood ? 'Analyzing...' : '+ Add More Food'),
                      ),
                      if (_extraItems.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Logging ${_extraItems.length + 1} items · '
                          '${(_result.calories + _extraItems.fold<double>(0, (sum, e) => sum + e.calories)).round()} kcal total',
                          style: TextStyle(fontSize: 12, color: AppColors.textMutedOf(context)),
                        ),
                      ],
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

enum _AddFoodChoice { scan, manual }

/// Matches `log_choice_sheet.dart`'s `_ChoiceTile` look — kept as its own
/// private copy here rather than sharing, since this sheet's copy/options
/// ("Add more food" vs "Add a meal") differ from the bottom-nav FAB's.
class _AddFoodChoiceTile extends StatelessWidget {
  const _AddFoodChoiceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: AppColors.accentOf(context).withValues(alpha: 0.12),
        child: Icon(icon, color: AppColors.accentOf(context)),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimaryOf(context),
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context)),
      ),
    );
  }
}

class _ExtraItemTile extends StatelessWidget {
  const _ExtraItemTile({required this.item, required this.onRemove});

  final _ExtraFoodItem item;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.dishName,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimaryOf(context),
                  ),
                ),
                Text(
                  '${item.grams.round()}g · ${item.calories.round()} kcal',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
                ),
              ],
            ),
          ),
          InkWell(
            onTap: onRemove,
            customBorder: const CircleBorder(),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(Icons.close_rounded, size: 18, color: AppColors.textMutedOf(context)),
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
