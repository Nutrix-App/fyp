import 'package:flutter/material.dart';

import '../data/dummy_food_data.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/added_item_card.dart';
import '../widgets/app_text_field.dart';
import '../widgets/meal_type_chip.dart';

/// Manual meal entry — reached from the bottom-nav "+" choice sheet
/// ("Log Manually") and from the Analyzing screen's error / low-confidence
/// "Log Manually" buttons.
///
/// DUMMY DATA for now ([dummyFoods]); "Log This Meal" only shows a
/// snackbar — no backend call yet.
///
/// Two states:
///  * **browse** — search, quick-add chips ("Recently Logged" /
///    "Frequently Used"), category filter, a "Suggested for `<meal>`"
///    section (from the clock), and a 2-column results grid.
///  * **cart** ("Confirm Your Meal") — the picked items with per-item
///    steppers + remove, a running total, meal-type chips, and "Log This
///    Meal". "+ Add Another Item" flips back to browse without losing the
///    cart.
class ManualLogScreen extends StatefulWidget {
  const ManualLogScreen({super.key, this.mealType, this.initialFood});

  /// Pre-selects the meal-type chips. Unknown / null -> falls back to the
  /// time-of-day suggestion ([suggestedMealSlot]).
  final String? mealType;

  /// A food to pre-add to the cart on open (e.g. a barcode-scanned
  /// product) — lands the screen directly on the "Confirm Your Meal" cart
  /// state instead of browse, so the user just reviews/confirms it.
  final DummyFood? initialFood;

  @override
  State<ManualLogScreen> createState() => _ManualLogScreenState();
}

class _ManualLogScreenState extends State<ManualLogScreen> {
  final _searchController = TextEditingController();

  final List<CartLine> _cart = [];
  String? _category;
  late bool _addingItem; // start on the browse state, unless pre-filled
  late String _mealType;

  @override
  void initState() {
    super.initState();
    _mealType = kMealTypeLabels.containsKey(widget.mealType)
        ? widget.mealType!
        : suggestedMealSlot(DateTime.now());
    final initialFood = widget.initialFood;
    if (initialFood != null) {
      _cart.add(CartLine(initialFood));
      _addingItem = false;
    } else {
      _addingItem = true;
    }
    _searchController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _showBrowse => _addingItem || _cart.isEmpty;

  List<DummyFood> get _filtered {
    final q = _searchController.text.trim().toLowerCase();
    return dummyFoods.where((f) {
      final matchesText = q.isEmpty || f.name.toLowerCase().contains(q);
      final matchesCat = _category == null || f.category == _category;
      return matchesText && matchesCat;
    }).toList();
  }

  bool get _showDiscovery => _searchController.text.trim().isEmpty && _category == null;

  void _addToCart(DummyFood food) {
    FocusScope.of(context).unfocus();
    setState(() {
      // Already in the cart? Just show it — its size/grams are edited on
      // the card, not by re-adding.
      if (!_cart.any((l) => l.food.name == food.name)) {
        _cart.add(CartLine(food));
      }
      _addingItem = false;
      _searchController.clear();
      _category = null;
    });
  }

  void _removeLine(CartLine line) => setState(() {
        _cart.remove(line);
        if (_cart.isEmpty) _addingItem = true;
      });

  /// A Small/Medium/Large chip was tapped — snap grams to that size.
  void _selectSize(CartLine line, String size) => setState(() {
        line.size = size;
        line.grams = line.food.gramsForSize(size);
      });

  /// The grams field was edited. Keep the number, but re-classify the
  /// plate size — auto-switching the selector and flashing a hint when the
  /// typed weight matches a different size (or blows past Large).
  void _editGrams(CartLine line, int grams) {
    final fit = portionFitForGrams(line.food, grams);
    setState(() {
      line.grams = grams;
      if (fit == PortionFit.exceedsLarge) {
        line.size = 'large'; // clamp the selector, but honour the grams
        _showPortionHint('This exceeds our Large portion size');
      } else if (fit.name != line.size) {
        line.size = fit.name;
        _showPortionHint('This looks like a ${portionSizeLabels[fit.name]} portion');
      }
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

  void _logMeal() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Manual logging isn\'t connected to the backend yet.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      body: SafeArea(
        bottom: false,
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
                      _showBrowse ? 'Log Manually' : 'Confirm Your Meal',
                      style: AppTextStyles.heading.copyWith(
                        color: AppColors.textPrimaryOf(context),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (!_showBrowse)
                    Text(
                      '${_cart.length} item${_cart.length == 1 ? '' : 's'}',
                      style: TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context)),
                    ),
                ],
              ),
            ),
            Expanded(child: _showBrowse ? _buildBrowse(context) : _buildCart(context)),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- browse ---

  Widget _buildBrowse(BuildContext context) {
    final results = _filtered;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppTextField(
            controller: _searchController,
            hint: 'Search food...',
            textInputAction: TextInputAction.search,
            suffixIcon: Icon(Icons.search_rounded, color: AppColors.textMutedOf(context)),
          ),
          const SizedBox(height: 16),
          if (_showDiscovery) ...[
            _quickAddRow(context, 'Recently Logged', recentlyLoggedNames),
            const SizedBox(height: 14),
            _quickAddRow(context, 'Frequently Used', frequentlyUsedNames),
            const SizedBox(height: 18),
            _suggestedSection(context),
            const SizedBox(height: 18),
          ],
          _label(context, 'CATEGORIES'),
          const SizedBox(height: 10),
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: foodCategories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final cat = foodCategories[i];
                return MealTypeChip(
                  label: cat,
                  selected: _category == cat,
                  onTap: () => setState(() => _category = _category == cat ? null : cat),
                );
              },
            ),
          ),
          const SizedBox(height: 18),
          _label(context, _category == null ? 'ALL DISHES' : _category!.toUpperCase()),
          const SizedBox(height: 10),
          if (results.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text('No dishes match your search.', style: AppTextStyles.body),
            )
          else
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.45,
              children: [for (final f in results) _FoodCard(food: f, onTap: () => _addToCart(f))],
            ),
        ],
      ),
    );
  }

  Widget _quickAddRow(BuildContext context, String title, List<String> names) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(context, title.toUpperCase()),
        const SizedBox(height: 8),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: names.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final food = foodByName(names[i]);
              return _QuickChip(food: food, onTap: () => _addToCart(food));
            },
          ),
        ),
      ],
    );
  }

  Widget _suggestedSection(BuildContext context) {
    final slot = kMealTypeLabels.containsKey(widget.mealType)
        ? widget.mealType!
        : suggestedMealSlot(DateTime.now());
    final items = suggestionsForSlot(slot);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(context, 'SUGGESTED FOR ${kMealTypeLabels[slot]!.toUpperCase()}'),
        const SizedBox(height: 8),
        SizedBox(
          height: 130,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) => SizedBox(
              width: 150,
              child: _FoodCard(food: items[i], onTap: () => _addToCart(items[i])),
            ),
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------------ cart ---

  Widget _buildCart(BuildContext context) {
    final totals = mealTotalsFor(_cart);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label(context, 'ADDED ITEMS'),
          const SizedBox(height: 10),
          for (final line in _cart) ...[
            AddedItemCard(
              key: ValueKey(line.food.name),
              line: line,
              onSizeSelected: (s) => _selectSize(line, s),
              onGramsEdited: (g) => _editGrams(line, g),
              onRemove: () => _removeLine(line),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 2),
          OutlinedButton.icon(
            onPressed: () => setState(() => _addingItem = true),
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
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                const Text(
                  'Meal Total',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 4),
                Text(
                  '${totals.calories} kcal',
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
                    _MacroLabel(label: 'PROTEIN', value: '${totals.proteinG}g'),
                    _MacroLabel(label: 'CARBS', value: '${totals.carbsG}g'),
                    _MacroLabel(label: 'FATS', value: '${totals.fatsG}g'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          ElevatedButton(
            onPressed: _logMeal,
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.check_circle_outline_rounded, size: 20),
                SizedBox(width: 8),
                Text('Log This Meal'),
              ],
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

/// 2-column grid card in the browse state — emoji + name + per-portion kcal.
class _FoodCard extends StatelessWidget {
  const _FoodCard({required this.food, required this.onTap});

  final DummyFood food;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: AppColors.cardOf(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.borderOf(context)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(food.emoji, style: const TextStyle(fontSize: 20)),
            Text(
              food.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimaryOf(context),
              ),
            ),
            Text(
              '${food.caloriesPerPortion} kcal / ${food.portionUnit}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: AppColors.textSecondaryOf(context)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small pill for the "Recently Logged" / "Frequently Used" rows — tap to
/// add straight to the cart.
class _QuickChip extends StatelessWidget {
  const _QuickChip({required this.food, required this.onTap});

  final DummyFood food;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.cardOf(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.borderOf(context)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(food.emoji, style: const TextStyle(fontSize: 15)),
            const SizedBox(width: 6),
            Text(
              food.name,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimaryOf(context),
              ),
            ),
          ],
        ),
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
