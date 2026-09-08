import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_text_field.dart';
import '../widgets/meal_type_chip.dart';

/// Manual meal entry — reached from the bottom-nav "+" choice sheet
/// ("Log Manually"), and from the Analyzing screen's error / low-confidence
/// "Log Manually" buttons.
///
/// DUMMY DATA for now: the dish list + per-100g values below are hardcoded,
/// and "Log This Meal" only shows a snackbar — no backend call yet.
class ManualLogScreen extends StatefulWidget {
  const ManualLogScreen({super.key, this.mealType});

  /// Pre-selects the "Meal Type" chips when set (carried from a Home
  /// "Today's Meals" card's "+"). Unknown / null -> falls back to dinner.
  final String? mealType;

  @override
  State<ManualLogScreen> createState() => _ManualLogScreenState();
}

class _ManualLogScreenState extends State<ManualLogScreen> {
  final _searchController = TextEditingController();
  final _gramsController = TextEditingController(text: '200');

  _DummyDish? _selected;
  int _grams = 200;
  late String _mealType;

  static const _portionPresets = {'Small': 100, 'Medium': 200, 'Large': 300};

  @override
  void initState() {
    super.initState();
    _mealType = kMealTypeLabels.containsKey(widget.mealType) ? widget.mealType! : 'dinner';
    _searchController.addListener(() => setState(() {}));
    _gramsController.addListener(_syncGramsFromField);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _gramsController.dispose();
    super.dispose();
  }

  void _syncGramsFromField() {
    final value = int.tryParse(_gramsController.text);
    if (value != null && value > 0 && value != _grams) {
      setState(() => _grams = value);
    }
  }

  void _setGrams(int grams) {
    _gramsController.text = grams.toString();
    setState(() => _grams = grams);
  }

  List<_DummyDish> get _matches {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return _dummyDishes;
    return _dummyDishes.where((d) => d.name.toLowerCase().contains(query)).toList();
  }

  void _logMeal() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Backend integration baad mein hoga — abhi manual log save nahi hota.'),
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
                      'Log Manually',
                      style: AppTextStyles.heading.copyWith(
                        color: AppColors.textPrimaryOf(context),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _selected == null ? _buildSearch(context) : _buildDetails(context),
            ),
          ],
        ),
      ),
    );
  }

  // ---- search / typeahead ----------------------------------------------------

  Widget _buildSearch(BuildContext context) {
    final matches = _matches;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: AppTextField(
            controller: _searchController,
            hint: 'Khana ka naam likhein...',
            textInputAction: TextInputAction.search,
            suffixIcon: Icon(Icons.search_rounded, color: AppColors.textMutedOf(context)),
          ),
        ),
        if (matches.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Text(
              'No dishes match "${_searchController.text.trim()}"',
              style: AppTextStyles.body,
            ),
          )
        else
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              itemCount: matches.length,
              separatorBuilder: (_, __) => Divider(height: 1, color: AppColors.borderOf(context)),
              itemBuilder: (context, i) {
                final dish = matches[i];
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    dish.name,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  subtitle: Text(
                    '${dish.calPer100} kcal / 100g',
                    style: TextStyle(fontSize: 12.5, color: AppColors.textMutedOf(context)),
                  ),
                  trailing: Icon(Icons.add_circle_outline_rounded, color: AppColors.accentOf(context)),
                  onTap: () {
                    FocusScope.of(context).unfocus();
                    setState(() => _selected = dish);
                  },
                );
              },
            ),
          ),
      ],
    );
  }

  // ---- selected dish: quantity + preview + meal type -----------------------

  Widget _buildDetails(BuildContext context) {
    final dish = _selected!;
    final factor = _grams / 100.0;
    int scaled(double per100) => (per100 * factor).round();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(dish.name, style: AppTextStyles.heading),
              ),
              TextButton(
                onPressed: () => setState(() => _selected = null),
                child: const Text('Change'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _sectionLabel(context, 'QUANTITY'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final entry in _portionPresets.entries)
                MealTypeChip(
                  label: entry.value == _grams ? '${entry.key} (${entry.value}g)' : entry.key,
                  selected: entry.value == _grams,
                  onTap: () => _setGrams(entry.value),
                ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: 160,
            child: AppTextField(
              label: 'Grams',
              controller: _gramsController,
              hint: 'e.g. 250',
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textInputAction: TextInputAction.done,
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
                  'Estimated Nutrition',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 4),
                Text(
                  '${scaled(dish.calPer100.toDouble())} kcal',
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
                    _MacroLabel(label: 'PROTEIN', value: '${scaled(dish.proteinPer100)}g'),
                    _MacroLabel(label: 'CARBS', value: '${scaled(dish.carbsPer100)}g'),
                    _MacroLabel(label: 'FATS', value: '${scaled(dish.fatsPer100)}g'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _sectionLabel(context, 'MEAL TYPE'),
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

  Widget _sectionLabel(BuildContext context, String text) => Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.textSecondaryOf(context),
          letterSpacing: 0.5,
        ),
      );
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

/// Hardcoded stand-in for a real food database. Mix of the 10 in-scope
/// dishes and common out-of-scope ones, so the search feels realistic.
/// per-100g values are rough dummy figures.
class _DummyDish {
  const _DummyDish(this.name, this.calPer100, this.carbsPer100, this.proteinPer100, this.fatsPer100);

  final String name;
  final int calPer100;
  final double carbsPer100;
  final double proteinPer100;
  final double fatsPer100;
}

const _dummyDishes = <_DummyDish>[
  _DummyDish('Chicken Biryani', 165, 20, 9, 6),
  _DummyDish('Aloo Gobi', 125, 15, 3, 6),
  _DummyDish('Aloo Mutter', 110, 13, 4, 5),
  _DummyDish('Bhindi Masala', 130, 10, 3, 8),
  _DummyDish('Bhutta (Boiled Corn)', 100, 21, 3, 1),
  _DummyDish('Chicken Wings', 290, 0, 27, 19),
  _DummyDish('Chicken Roast', 237, 0, 27, 13),
  _DummyDish('Mutton Chops', 280, 3, 25, 19),
  _DummyDish('Gajar Ka Halwa', 270, 28, 4, 16),
  _DummyDish('Gulab Jamun', 320, 45, 4, 14),
  _DummyDish('Haleem', 180, 14, 12, 8),
  _DummyDish('Chicken Pulao', 190, 24, 8, 6),
  _DummyDish('Nihari', 250, 6, 18, 17),
  _DummyDish('Chapli Kabab', 260, 5, 17, 19),
  _DummyDish('Chicken Karahi', 175, 5, 16, 10),
  _DummyDish('Daal Chawal', 150, 26, 6, 2),
  _DummyDish('Samosa', 290, 30, 5, 17),
  _DummyDish('Chana Chaat', 160, 22, 7, 4),
  _DummyDish('Rasgulla', 190, 40, 4, 2),
  _DummyDish('Sooji Halwa', 350, 45, 5, 17),
];
