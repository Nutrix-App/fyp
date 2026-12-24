import 'dart:async';

import 'package:flutter/material.dart';

import '../models/analysis_result.dart' show PortionUnit;
import '../models/manual_food.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/food_service.dart';
import '../services/meal_service.dart';
import '../services/portion_preferences.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/meal_slot.dart';
import '../widgets/added_item_card.dart';
import '../widgets/auth_error_banner.dart';
import '../widgets/food_search_panel.dart';
import '../widgets/loading_button_child.dart';
import '../widgets/meal_type_chip.dart';

/// Manual meal entry — reached from the bottom-nav "+" choice sheet
/// ("Log Manually"), from a barcode scan, and from the Analyzing screen's
/// error / low-confidence "Log Manually" buttons.
///
/// Two states:
///  * **search** — the food list (2,488 foods from
///    final_consolidated_dataset.xlsx, `GET /api/foods/search`), searched
///    by English or Roman Urdu name. An empty box lists the 46 photo
///    dishes.
///  * **cart** ("Confirm Your Meal") — the picked foods. A photo dish asks
///    its portion question (same grams and calories as the photo path);
///    any other food takes grams. Meal type, meal total, and "Log This
///    Meal", which saves one meal log per food (`POST /api/meals`,
///    `entryMethod: manual`). "+ Add Another Item" goes back to search
///    without losing the cart.
class ManualLogScreen extends StatefulWidget {
  const ManualLogScreen({
    super.key,
    this.mealType,
    this.initialFood,
    this.foodService,
    this.mealService,
    this.tokenStorage,
    this.portionPreferences,
  });

  /// Pre-selects the meal-type chips. Unknown / null -> falls back to the
  /// time-of-day suggestion ([suggestedMealSlot]).
  final String? mealType;

  /// A food to pre-add on open (a barcode-scanned product): the screen
  /// opens on the cart.
  final ManualFood? initialFood;

  /// Injectable for tests.
  final FoodService? foodService;
  final MealService? mealService;
  final TokenStorage? tokenStorage;

  /// Per-dish "last katori/plate choice" — the same memory the photo path
  /// uses. Injectable for tests.
  final PortionPreferences? portionPreferences;

  @override
  State<ManualLogScreen> createState() => _ManualLogScreenState();
}

class _ManualLogScreenState extends State<ManualLogScreen> {
  final List<ManualLogLine> _cart = [];
  late bool _addingItem; // search state, unless pre-filled
  late String _mealType;
  bool _isLogging = false;
  String? _errorMessage;

  late final FoodService _foodService = widget.foodService ?? FoodService();
  late final MealService _mealService = widget.mealService ?? MealService();
  late final TokenStorage _tokenStorage = widget.tokenStorage ?? SecureTokenStorage();
  late final PortionPreferences _portionPrefs =
      widget.portionPreferences ?? const SharedPrefsPortionPreferences();

  @override
  void initState() {
    super.initState();
    _mealType = kMealTypeLabels.containsKey(widget.mealType)
        ? widget.mealType!
        : suggestedMealSlot(DateTime.now());
    final initialFood = widget.initialFood;
    if (initialFood != null) {
      final line = ManualLogLine(initialFood);
      _cart.add(line);
      _applyLastContainer(line);
      _addingItem = false;
    } else {
      _addingItem = true;
    }
  }

  bool get _showSearch => _addingItem || _cart.isEmpty;

  static bool _sameFood(ManualFood a, ManualFood b) =>
      a.id != null && b.id != null ? a.id == b.id : a.dishName == b.dishName;

  void _addToCart(ManualFood food) {
    FocusScope.of(context).unfocus();
    setState(() {
      // Already in the cart? Just show it — its portion is edited on the
      // card, not by adding it again.
      if (!_cart.any((l) => _sameFood(l.food, food))) {
        final line = ManualLogLine(food);
        _cart.add(line);
        _applyLastContainer(line);
      }
      _addingItem = false;
      _errorMessage = null;
    });
  }

  /// "Katori ya Plate?" starts on the user's last choice for this dish
  /// (stored on the device, shared with the photo path), once it loads —
  /// unless the user has already changed the answer.
  Future<void> _applyLastContainer(ManualLogLine line) async {
    final key = line.food.nutrixKey;
    if (key == null || !(line.food.photoDish?.asksContainer ?? false)) return;
    final last = await _portionPrefs.lastContainer(key);
    if (!mounted || last == null || !_cart.contains(line)) return;
    if (line.applyLastContainer(last)) setState(() {});
  }

  void _removeLine(ManualLogLine line) => setState(() {
    _cart.remove(line);
    if (_cart.isEmpty) _addingItem = true;
  });

  Future<void> _logMeal() async {
    setState(() {
      _isLogging = true;
      _errorMessage = null;
    });
    var saved = 0;
    final total = _cart.length;
    try {
      final token = await _tokenStorage.readToken();
      if (token == null) throw const AuthException('Please log in again.');

      // One meal log per food, all with the same meal type (MealLog holds
      // one dish per document — same as Confirm & Log's extra items).
      for (final line in List.of(_cart)) {
        await _mealService.logManualLine(token: token, line: line, mealType: _mealType);
        // Remember katori vs plate per dish (next meal's default, photo or
        // manual).
        rememberContainer(_portionPrefs, line);
        saved++;
      }
      if (!mounted) return;
      // Back to Home — its didPopNext() refetches today's meals.
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        // Foods already saved leave the cart, so "Log This Meal" again
        // sends only the rest (no duplicates).
        _cart.removeRange(0, saved);
        _errorMessage = saved == 0
            ? e.message
            : '${e.message} $saved of $total items saved — tap Log This Meal '
                  'to save the rest.';
      });
    } finally {
      if (mounted) setState(() => _isLogging = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      // No bottom nav here, so keep clear of the phone's gesture bar too.
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 20, 4),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_rounded),
                    color: AppColors.textPrimaryOf(context),
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      _showSearch ? 'Log Manually' : 'Confirm Your Meal',
                      style: AppTextStyles.headingOf(context).copyWith(
                        color: AppColors.textPrimaryOf(context),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (!_showSearch)
                    Text(
                      '${_cart.length} item${_cart.length == 1 ? '' : 's'}',
                      style: TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context)),
                    ),
                ],
              ),
            ),
            Expanded(
              child: _showSearch
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                      child: FoodSearchPanel(
                        foodService: _foodService,
                        tokenStorage: _tokenStorage,
                        onPick: _addToCart,
                      ),
                    )
                  : _buildCart(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCart(BuildContext context) {
    final totals = manualTotals(_cart);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _label(context, 'ADDED ITEMS'),
          const SizedBox(height: 10),
          for (final line in _cart) ...[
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
              onRemove: () => _removeLine(line),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 2),
          OutlinedButton.icon(
            onPressed: _isLogging ? null : () => setState(() => _addingItem = true),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Add Another Item'),
          ),
          const SizedBox(height: 24),
          _label(context, 'MEAL TYPE'),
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
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Text(
                  'Meal Total',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context)),
                ),
                const SizedBox(height: 4),
                Text(
                  '${totals.calories.round()} kcal',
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
                    _MacroLabel(label: 'PROTEIN', value: '${totals.protein.round()}g'),
                    _MacroLabel(label: 'CARBS', value: '${totals.carbs.round()}g'),
                    _MacroLabel(label: 'FATS', value: '${totals.fats.round()}g'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          AuthErrorBanner(message: _errorMessage),
          ElevatedButton(
            onPressed: _isLogging ? null : _logMeal,
            child: LoadingButtonChild(
              isLoading: _isLogging,
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle_outline_rounded, size: 20),
                  SizedBox(width: 8),
                  Text('Log This Meal'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(BuildContext context, String text) => Text(
    text,
    style: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: AppColors.textSecondaryOf(context),
      letterSpacing: 0.5,
    ),
  );
}

/// Saves [line]'s katori/plate answer as its dish's last choice. Shared
/// with Confirm & Log's manually added extras.
void rememberContainer(PortionPreferences prefs, ManualLogLine line) {
  final key = line.food.nutrixKey;
  final unit = line.answer?.unit;
  if (key == null || (unit != PortionUnit.katori && unit != PortionUnit.plate)) return;
  unawaited(prefs.saveContainer(key, unit!));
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
