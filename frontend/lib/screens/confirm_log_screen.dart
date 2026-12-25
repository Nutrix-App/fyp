import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/barcode_service.dart';
import '../models/analysis_result.dart';
import '../models/manual_food.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/food_service.dart';
import '../services/meal_service.dart';
import '../services/portion_preferences.dart';
import '../services/token_storage.dart';
import 'barcode_scanner_screen.dart';
import 'log_screen.dart';
import 'manual_log_screen.dart' show rememberContainer;
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/added_item_card.dart';
import '../widgets/auth_error_banner.dart';
import '../widgets/food_search_panel.dart';
import '../widgets/loading_button_child.dart';
import '../widgets/meal_type_chip.dart';
import '../widgets/portion_question.dart';

/// One extra food item scanned via "Add More Food" (camera →
/// [MealService.analyzePhoto]). Manually added extras are
/// [ManualLogLine]s instead (`_manualExtras`), editable like on Manual Log.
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
    this.portionType,
    this.suggestedPortion,
  });

  factory _ExtraFoodItem.fromAnalysisResult(AnalysisResult result) => _ExtraFoodItem(
    dishName: dishDisplayName(result.dish),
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
    portionType: result.portionType,
    // Not confirmed by the user (no portion question for extras), so only
    // the photo's suggestion is stored.
    suggestedPortion: result.portionSuggestion?.toLogJson(result.weightGrams),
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
  final String? portionType;
  final Map<String, dynamic>? suggestedPortion;
}

/// Post-analysis confirm/edit screen — design/confirm and log.png.
/// Shows the dish from POST /analyze and asks its portion question
/// (pieces / katori-or-plate / chamach) with the photo's suggestion
/// pre-selected; grams and calories update live. "Confirm & Log" saves the
/// meal (POST /api/meals) with both the suggested and the confirmed
/// portion.
class ConfirmLogScreen extends StatefulWidget {
  const ConfirmLogScreen({
    super.key,
    this.initialResult,
    this.imageBytes,
    this.initialMealType,
    this.mealService,
    this.tokenStorage,
    this.portionPreferences,
    this.foodService,
    this.barcodeService,
    this.scanPhoto,
    this.scanBarcode,
    this.initiallyManuallySelected = false,
  });

  /// "Add More Food → Barcode Scan" lookup — injectable for tests.
  final BarcodeService? barcodeService;

  /// Opens the Scan Food camera and returns the photo (null: closed).
  /// Tests pass a fake; the real one is the same camera screen as the "+".
  final Future<Uint8List?> Function(BuildContext context)? scanPhoto;

  /// Opens the barcode scanner and returns the code (null: closed).
  final Future<String?> Function(BuildContext context)? scanBarcode;

  /// Food-list search for "Add More Food → Log Manually" — injectable
  /// for tests.
  final FoodService? foodService;

  /// The dish in [initialResult] was picked by the user (a suggestion
  /// button on Analyzing's out-of-scope card), not predicted — shown as
  /// "Manually selected" and logged as manually adjusted.
  final bool initiallyManuallySelected;

  /// Defaults to the dummy Biryani result if not provided (e.g.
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

  /// Per-dish "last katori/plate choice" memory — injectable for tests.
  final PortionPreferences? portionPreferences;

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

  /// The user changed the pre-selected portion answer.
  bool _isPortionAdjusted = false;

  /// The current answer to the portion question, and the answer the screen
  /// pre-selected for it (the photo's suggestion, in the user's last
  /// container for this dish). Null when there is no question to ask
  /// (unrecognized result, or a dish without reference data).
  PortionAnswer? _answer;
  PortionAnswer? _suggestedAnswer;
  bool _isLoading = false;
  String? _errorMessage;

  /// True once the main dish is saved but a later item failed. A retry
  /// then sends only the items not saved yet (no duplicates), and the main
  /// dish can no longer be edited (a change would not be saved).
  bool _mainLogged = false;

  /// Extra items added via "Add More Food" (Section: multi-item logging
  /// from the same Confirm & Log screen) — logged as their own
  /// `POST /api/meals` calls alongside the primary [_result] item, since
  /// `MealLog` is a single-dish-per-document schema (no backend change
  /// needed to support this).
  final List<_ExtraFoodItem> _extraItems = [];

  /// Extras picked from the food list ("Log Manually") — each one a meal
  /// log with `entryMethod: manual`, its portion editable on its card.
  final List<ManualLogLine> _manualExtras = [];
  bool _isAddingFood = false;
  String _addingLabel = 'Analyzing...';

  late final MealService _mealService = widget.mealService ?? MealService();
  late final TokenStorage _tokenStorage = widget.tokenStorage ?? SecureTokenStorage();
  late final FoodService _foodService = widget.foodService ?? FoodService();
  late final PortionPreferences _portionPrefs =
      widget.portionPreferences ?? const SharedPrefsPortionPreferences();

  @override
  void initState() {
    super.initState();
    _result = widget.initialResult ?? dummyAnalysisResult;
    // Pre-select the meal type from the Home card that started this flow;
    // ignore anything that isn't one of the four known keys.
    _mealType = kMealTypeLabels.containsKey(widget.initialMealType)
        ? widget.initialMealType!
        : _defaultMealType;
    _isManuallyCorrected = widget.initiallyManuallySelected;
    _resetPortion();
    _applyLastContainer();
  }

  /// Pre-selects the photo's suggestion for the current dish.
  void _resetPortion() {
    final ref = dishReferenceData[_result.dish];
    if (!_result.isRecognized || ref == null) {
      _answer = null;
      _suggestedAnswer = null;
      return;
    }
    _answer = _result.portionSuggestion ?? ref.suggest(_result.portionSize);
    _suggestedAnswer = _answer;
    _isPortionAdjusted = false;
  }

  /// "Katori ya Plate?" defaults to the user's last choice for this dish
  /// (stored on the device). Only applied while the user hasn't touched
  /// the question yet.
  Future<void> _applyLastContainer() async {
    final dish = _result.dish;
    final ref = dishReferenceData[dish];
    if (_answer == null || ref == null || !ref.asksContainer) return;
    final last = await _portionPrefs.lastContainer(dish);
    if (!mounted || last == null || _isPortionAdjusted || _result.dish != dish) return;
    if (last == _answer!.unit) return;
    final answer = ref.suggest(_result.portionSize, container: last);
    setState(() {
      _answer = answer;
      _suggestedAnswer = answer;
      _result = recalculateForPortion(current: _result, answer: answer);
    });
  }

  void _onAnswerChanged(PortionAnswer answer) {
    if (_mainLogged) return;
    setState(() {
      _answer = answer;
      _result = recalculateForPortion(current: _result, answer: answer);
      _isPortionAdjusted = true;
    });
  }

  /// Katori <-> plate: the photo's tier is re-applied in the new container
  /// (e.g. medium = 1 katori or ½ plate).
  void _onContainerChanged(PortionUnit container) {
    final ref = dishReferenceData[_result.dish];
    if (ref == null || _answer?.unit == container) return;
    _onAnswerChanged(ref.suggest(_result.portionSize, container: container));
  }

  /// Switches to a hand-picked dish: its own portion suggestion, with grams
  /// and calories recomputed — then, like on open, the user's last
  /// katori/plate choice for that dish is applied once it has loaded.
  void _switchDish(String dish) {
    if (_mainLogged || dish == _result.dish) return;
    setState(() {
      _result = recalculateForDish(current: _result, newDish: dish);
      _isManuallyCorrected = true;
      _resetPortion();
    });
    _applyLastContainer();
  }

  /// The alternative / suggested dish keys ml_service sent, in order, that
  /// the picker should offer first.
  List<String> get _priorityDishes => [
    if (_result.alternativeDish != null) _result.alternativeDish!,
    ..._result.suggestions,
  ].where((key) => dishDisplayNames.containsKey(key) && key != _result.dish).toSet().toList();

  Future<void> _pickDish() async {
    if (_mainLogged) return;
    final searchController = TextEditingController();
    final priority = _priorityDishes;
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          final query = searchController.text.trim().toLowerCase();
          bool matchesQuery(String key) => dishDisplayNames[key]!.toLowerCase().contains(query);
          // ml_service's alternative / suggested dishes first, then all 46
          // supported dishes A-Z.
          final matches = [
            ...priority.where(matchesQuery),
            ...dishDisplayNames.keys.where((key) => !priority.contains(key) && matchesQuery(key)),
          ];

          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Not right? Change dish', style: AppTextStyles.headingOf(context)),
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
                              style: AppTextStyles.bodyOf(context),
                            ),
                          )
                        : ListView(
                            shrinkWrap: true,
                            children: [
                              for (final key in matches)
                                ListTile(
                                  leading: priority.contains(key)
                                      ? const Icon(
                                          Icons.auto_awesome_rounded,
                                          color: AppColors.primary,
                                        )
                                      : null,
                                  title: Text(dishDisplayNames[key]!),
                                  subtitle: priority.contains(key)
                                      ? const Text('Likely match')
                                      : null,
                                  trailing: key == _result.dish
                                      ? const Icon(Icons.check_rounded, color: AppColors.primary)
                                      : null,
                                  onTap: () => Navigator.of(context).pop(key),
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
      _switchDish(selected);
    }
  }

  /// "Add More Food" — opens a choice sheet (Scan Food / Log Manually),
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
            Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Add more food', style: AppTextStyles.headingOf(context)),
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
            _AddFoodChoiceTile(
              icon: Icons.qr_code_scanner_rounded,
              title: 'Barcode Scan',
              subtitle: 'Scan a packet to add it',
              onTap: () => Navigator.pop(context, _AddFoodChoice.barcode),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (!mounted || choice == null) return;
    switch (choice) {
      case _AddFoodChoice.scan:
        await _scanMoreFood();
      case _AddFoodChoice.manual:
        await _manualAddFood();
      case _AddFoodChoice.barcode:
        await _barcodeAddFood();
    }
  }

  static Future<Uint8List?> _openScanFood(BuildContext context) =>
      Navigator.of(context).push<Uint8List>(MaterialPageRoute(builder: (_) => const LogScreen(returnPhoto: true)));

  static Future<String?> _openBarcodeScanner(BuildContext context) =>
      Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()));

  /// "Barcode Scan": the packet's product from Open Food Facts joins this
  /// meal like a food picked in Log Manually (grams, editable on its card).
  Future<void> _barcodeAddFood() async {
    final code = await (widget.scanBarcode ?? _openBarcodeScanner)(context);
    if (code == null || !mounted) return;
    setState(() {
      _isAddingFood = true;
      _addingLabel = 'Looking up...';
    });
    try {
      final food = await (widget.barcodeService ?? BarcodeService()).lookup(code);
      if (!mounted) return;
      if (food == null) {
        _showSnack('Product not found. Add it with Log Manually instead.');
        return;
      }
      setState(() => _manualExtras.add(ManualLogLine(food)));
    } on BarcodeLookupException catch (e) {
      if (mounted) _showSnack(e.message);
    } finally {
      if (mounted) setState(() => _isAddingFood = false);
    }
  }

  Future<void> _scanMoreFood() async {
    // The same Scan Food camera as the "+" (live preview, flash, gallery).
    final bytes = await (widget.scanPhoto ?? _openScanFood)(context);
    if (bytes == null || !mounted) return; // closed without a photo

    setState(() {
      _isAddingFood = true;
      _addingLabel = 'Analyzing...';
    });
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
    final selected = await showModalBottomSheet<ManualFood>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
        child: SafeArea(
          child: SizedBox(
            height: MediaQuery.of(sheetContext).size.height * 0.7,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Add Food Manually', style: AppTextStyles.headingOf(context)),
                  const SizedBox(height: 12),
                  Expanded(
                    child: FoodSearchPanel(
                      foodService: _foodService,
                      tokenStorage: _tokenStorage,
                      autofocus: true,
                      onPick: (food) => Navigator.of(sheetContext).pop(food),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (selected != null && mounted) {
      final line = ManualLogLine(selected);
      setState(() => _manualExtras.add(line));
      // Same katori/plate memory as the main dish.
      final key = selected.nutrixKey;
      if (key != null && (selected.photoDish?.asksContainer ?? false)) {
        final last = await _portionPrefs.lastContainer(key);
        if (mounted && last != null && _manualExtras.contains(line) && line.applyLastContainer(last)) {
          setState(() {});
        }
      }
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
    // Items saved in this attempt. Anything saved leaves the list (or, for
    // the main dish, sets _mainLogged), so a retry after a failure sends
    // only what is not saved yet — no duplicates.
    final toSave = (_mainLogged ? 0 : 1) + _extraItems.length + _manualExtras.length;
    var savedMain = false;
    var savedExtras = 0;
    var savedManual = 0;
    try {
      final token = await _tokenStorage.readToken();
      if (token == null) {
        throw const AuthException('Please log in again.');
      }

      final displayName = dishDisplayName(_result.dish);
      final answer = _answer;
      final suggested = _suggestedAnswer;

      if (!_mainLogged) {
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
          isManuallyAdjusted: _isManuallyCorrected || _isPortionAdjusted,
          portionType: answer == null ? null : _result.portionType,
          suggestedPortion: suggested?.toLogJson(
            gramsForPortion(suggested, dishReferenceData[_result.dish]!.unitsG),
          ),
          confirmedPortion: answer?.toLogJson(_result.weightGrams),
        );

        savedMain = true;

        // Remember katori vs plate for this dish (next meal's default).
        if (answer != null &&
            (answer.unit == PortionUnit.katori || answer.unit == PortionUnit.plate)) {
          unawaited(_portionPrefs.saveContainer(_result.dish, answer.unit));
        }
      }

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
          portionType: item.portionType,
          suggestedPortion: item.suggestedPortion,
        );
        savedExtras++;
      }
      for (final line in _manualExtras) {
        await _mealService.logManualLine(token: token, line: line, mealType: _mealType);
        rememberContainer(_portionPrefs, line);
        savedManual++;
      }
      if (!mounted) return;

      // Back to Home (skips the Log/Analyzing screens still on the
      // stack) — HomeScreen's RouteAware.didPopNext() picks up from
      // here and refetches, so the new meal and updated totals show up
      // without needing an app restart.
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on AuthException catch (e) {
      if (!mounted) return;
      final saved = (savedMain ? 1 : 0) + savedExtras + savedManual;
      setState(() {
        if (savedMain) _mainLogged = true;
        _extraItems.removeRange(0, savedExtras);
        _manualExtras.removeRange(0, savedManual);
        _errorMessage = saved == 0
            ? e.message
            : '${e.message} $saved of $toSave items saved — tap Confirm & Log '
                  'to save the rest.';
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final recognized = _result.isRecognized;
    final displayName = recognized ? dishDisplayName(_result.dish) : "We couldn't recognize this dish";
    final alternative = recognized && !_isManuallyCorrected ? _result.alternativeDish : null;
    final showAlternative = alternative != null && dishDisplayNames.containsKey(alternative);
    final showLowConfidenceWarning =
        recognized &&
        !_isManuallyCorrected &&
        !showAlternative &&
        (_result.lowConfidence || _result.confidence < lowConfidenceThreshold);
    final ref = dishReferenceData[_result.dish];
    // Once the AI is confident enough (>= lowConfidenceThreshold), manual
    // dish-correction is no longer offered — a high-confidence prediction
    // shouldn't invite second-guessing. Still shown for genuinely
    // unrecognized results (its own "Select Dish Manually" flow) and for a
    // low-confidence result, and stays available after a manual correction
    // in case the user wants to correct it again.
    final showEditDish =
        !recognized ||
        _isManuallyCorrected ||
        _result.lowConfidence ||
        _result.confidence < lowConfidenceThreshold;

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      body: Column(
        children: [
          SizedBox(
            width: double.infinity, // full-width photo, not button-wide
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
                  // The photo runs under the status bar on purpose; the end
                  // of the list stays clear of the phone's gesture bar.
                  padding: EdgeInsets.fromLTRB(20, 32, 20, 24 + MediaQuery.of(context).padding.bottom),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(displayName, style: AppTextStyles.headingOf(context)),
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
                          if (showEditDish && !_mainLogged)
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
                                      "This isn't one of our 46 supported dishes. Weight and "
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
                      if (showAlternative && !_mainLogged) ...[
                        const SizedBox(height: 12),
                        _AlternativeDishBanner(
                          dishName: dishDisplayNames[alternative]!,
                          onSwitch: () => _switchDish(alternative),
                        ),
                      ],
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
                              // Fixed once the main dish is saved — the rest
                              // of the meal is saved with the same type.
                              onTap: _mainLogged
                                  ? () {}
                                  : () => setState(() => _mealType = entry.key),
                            ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Portion',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),
                      if (_result.maskUncertain) ...[
                        const SizedBox(height: 8),
                        const _MaskUncertainNote(),
                      ],
                      const SizedBox(height: 10),
                      if (ref != null && _answer != null)
                        PortionQuestion(
                          dish: ref,
                          answer: _answer!,
                          grams: _result.weightGrams,
                          calories: _result.calories,
                          onAnswerChanged: _onAnswerChanged,
                          onContainerChanged: _onContainerChanged,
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
                            Text(
                              'Total Nutrients Estimated',
                              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context)),
                            ),
                            const SizedBox(height: 4),
                            // Read-only — calories are always derived from
                            // grams (the Portion answer above), never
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
                      if (_extraItems.isNotEmpty || _manualExtras.isNotEmpty) ...[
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
                        for (final line in _manualExtras) ...[
                          AddedItemCard(
                            key: ObjectKey(line),
                            line: line,
                            onAnswerChanged: (a) => setState(() {
                              line.answer = a;
                              line.portionTouched = true;
                            }),
                            onGramsChanged: (g) => setState(() => line.grams = g),
                            onPiecesChanged: (count, size) => setState(() {
                              line.pieceCount = count;
                              line.pieceSize = size;
                            }),
                            onRemove: () => setState(() => _manualExtras.remove(line)),
                          ),
                          const SizedBox(height: 8),
                        ],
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
                        label: Text(_isAddingFood ? _addingLabel : 'Add More Food'),
                      ),
                      if (_extraItems.isNotEmpty || _manualExtras.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Logging ${_extraItems.length + _manualExtras.length + 1} items · '
                          '${(_result.calories + _extraItems.fold<double>(0, (sum, e) => sum + e.calories) + manualTotals(_manualExtras).calories).round()} kcal total',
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

enum _AddFoodChoice { scan, manual, barcode }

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

/// ml_service flagged a look-alike runner-up (`alternative_dish`): offer a
/// one-tap switch to it.
class _AlternativeDishBanner extends StatelessWidget {
  const _AlternativeDishBanner({required this.dishName, required this.onSwitch});

  final String dishName;
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.compare_arrows_rounded, color: AppColors.warning, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'This could also be $dishName.',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimaryOf(context),
                height: 1.3,
              ),
            ),
          ),
          TextButton(
            onPressed: onSwitch,
            child: Text('Switch to $dishName'),
          ),
        ],
      ),
    );
  }
}

/// Rule A result (`mask_uncertain`): the portion is only the dish's medium
/// default, so ask the user to check it.
class _MaskUncertainNote extends StatelessWidget {
  const _MaskUncertainNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.info.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, color: AppColors.info, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Mask theek nahi bana, portion confirm karein',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimaryOf(context),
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
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimaryOf(context),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(fontSize: 10.5, color: AppColors.textMutedOf(context), letterSpacing: 0.3),
        ),
      ],
    );
  }
}
