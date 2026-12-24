import 'dart:async';

import 'package:flutter/material.dart';

import '../models/food_category.dart';
import '../models/manual_food.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/food_service.dart';
import '../services/recent_foods.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'expanding_search_field.dart';

/// Manual Log's food picker (2,488 foods, English or Roman Urdu names), used
/// by Manual Log and by Confirm & Log's "+ Add More Food -> Log Manually".
///
/// With an empty search box it shows the browse view: Recent foods, a grid of
/// categories ("Browse by category") and a "Photo dishes" card. Tapping a
/// category or the card lists those foods; typing searches the whole list.
/// Calls [onPick] with the tapped food.
class FoodSearchPanel extends StatefulWidget {
  const FoodSearchPanel({
    super.key,
    required this.onPick,
    required this.foodService,
    required this.tokenStorage,
    this.autofocus = false,
    this.shrinkWrap = false,
    this.recentFoods,
  });

  final ValueChanged<ManualFood> onPick;
  final FoodService foodService;
  final TokenStorage tokenStorage;
  final bool autofocus;

  /// True inside a bottom sheet (the list sizes to its content).
  final bool shrinkWrap;

  /// Where recent picks are kept (tests pass their own).
  final RecentFoods? recentFoods;

  @override
  State<FoodSearchPanel> createState() => _FoodSearchPanelState();
}

/// What the list under the box shows.
enum _Listing { browse, category, photoDishes, search }

class _FoodSearchPanelState extends State<FoodSearchPanel> {
  static const _debounce = Duration(milliseconds: 300);

  final _controller = TextEditingController();
  late final RecentFoods _recentFoods = widget.recentFoods ?? RecentFoods();
  Timer? _timer;

  _Listing _listing = _Listing.browse;
  FoodCategory? _category;

  FoodCategories? _categories;
  bool _categoriesLoading = true;
  String? _categoriesError;
  List<ManualFood> _recent = const [];

  List<ManualFood> _foods = const [];
  bool _loading = false;
  String? _error;
  int _request = 0; // ignores answers to superseded requests

  @override
  void initState() {
    super.initState();
    _loadCategories();
    _recentFoods.load().then((list) {
      if (mounted) setState(() => _recent = list);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<String> _token() async {
    final token = await widget.tokenStorage.readToken();
    if (token == null) throw const AuthException('Please log in again.');
    return token;
  }

  Future<void> _loadCategories() async {
    setState(() {
      _categoriesLoading = true;
      _categoriesError = null;
    });
    try {
      final categories = await widget.foodService.categories(token: await _token());
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _categoriesLoading = false;
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _categoriesError = e.message;
        _categoriesLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _categoriesError = 'Could not load categories. Please try again.';
        _categoriesLoading = false;
      });
    }
  }

  void _onChanged(String text) {
    _timer?.cancel();
    final query = text.trim();
    if (query.isEmpty) {
      // Back to where the box was empty: the category or card still open, else browse.
      setState(() => _listing = _category != null ? _Listing.category : _Listing.browse);
      if (_category != null) _load(category: _category!.key);
      return;
    }
    _timer = Timer(_debounce, () {
      setState(() => _listing = _Listing.search);
      _load(query: query);
    });
  }

  void _openCategory(FoodCategory category) {
    setState(() {
      _category = category;
      _listing = _Listing.category;
    });
    _load(category: category.key);
  }

  void _openPhotoDishes() {
    setState(() {
      _category = null;
      _listing = _Listing.photoDishes;
    });
    _load(); // an empty search lists the photo dishes
  }

  void _backToBrowse() {
    _controller.clear();
    setState(() {
      _category = null;
      _listing = _Listing.browse;
      _request++; // drop any answer still on its way
    });
  }

  Future<void> _load({String query = '', String? category}) async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final foods = await widget.foodService.search(token: await _token(), query: query, category: category);
      if (!mounted || request != _request) return;
      setState(() {
        _foods = foods;
        _loading = false;
      });
    } on AuthException catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      // e.g. secure storage unavailable — never leave the spinner up.
      if (!mounted || request != _request) return;
      setState(() {
        _error = 'Could not load foods. Please try again.';
        _loading = false;
      });
    }
  }

  void _retry() {
    switch (_listing) {
      case _Listing.search:
        _load(query: _controller.text.trim());
      case _Listing.category:
        _load(category: _category!.key);
      case _Listing.photoDishes:
        _load();
      case _Listing.browse:
        _loadCategories();
    }
  }

  void _pick(ManualFood food) {
    _recentFoods.add(food).then((list) {
      if (mounted) setState(() => _recent = list);
    });
    widget.onPick(food);
  }

  @override
  Widget build(BuildContext context) {
    final total = _categories?.total;
    return Column(
      mainAxisSize: widget.shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExpandingSearchField(
          key: const Key('food-search'),
          controller: _controller,
          startExpanded: widget.autofocus,
          hint: total == null
              ? 'Search food (English or Roman Urdu)...'
              : 'Search ${_thousands(total)} foods (English or Roman Urdu)',
          onChanged: _onChanged,
          title: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'What did you eat?',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimaryOf(context)),
              ),
              const SizedBox(height: 2),
              Text(
                total == null ? 'Tap search, English or Roman Urdu' : '${_thousands(total)} foods · English or Roman Urdu',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (widget.shrinkWrap) _body(context) else Expanded(child: _body(context)),
      ],
    );
  }

  Widget _body(BuildContext context) {
    switch (_listing) {
      case _Listing.browse:
        return _browse(context);
      case _Listing.category:
        return _foodList(context, header: _listHeader(context, _category!.name, _category!.count));
      case _Listing.photoDishes:
        return _foodList(
          context,
          header: _listHeader(context, 'Photo dishes', _categories?.photoDishCount ?? _foods.length),
        );
      case _Listing.search:
        return _foodList(context, header: _label(context, 'RESULTS'));
    }
  }

  Widget _label(BuildContext context, String text) => Text(
    text,
    style: TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      color: AppColors.textSecondaryOf(context),
      letterSpacing: 0.8,
    ),
  );

  /// "‹ Rice & Biryani · 169 foods" above a category's list.
  Widget _listHeader(BuildContext context, String title, int count) => Row(
    children: [
      IconButton(
        key: const Key('food-list-back'),
        tooltip: 'All categories',
        onPressed: _backToBrowse,
        icon: Icon(Icons.chevron_left_rounded, color: AppColors.textPrimaryOf(context)),
        visualDensity: VisualDensity.compact,
      ),
      Expanded(
        child: Text(
          title,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimaryOf(context)),
        ),
      ),
      Text('$count foods', style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context))),
    ],
  );

  Widget _browse(BuildContext context) {
    return ListView(
      shrinkWrap: widget.shrinkWrap,
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (_recent.isNotEmpty) ...[
          _label(context, 'RECENT'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final food in _recent)
                ActionChip(
                  label: Text(food.title),
                  onPressed: () => _pick(food),
                  backgroundColor: AppColors.accentOf(context).withValues(alpha: 0.12),
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  labelStyle: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.accentOf(context),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        Row(
          children: [
            Expanded(child: _label(context, 'BROWSE BY CATEGORY')),
            if (_categories != null)
              Text(
                '${_categories!.categories.length} categories',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (_categoriesLoading)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else if (_categoriesError != null)
          _errorBox(context, _categoriesError!, _loadCategories)
        else
          GridView.count(
            crossAxisCount: 3,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.92,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final c in _categories!.categories) _CategoryTile(category: c, onTap: () => _openCategory(c)),
            ],
          ),
        const SizedBox(height: 14),
        _PhotoDishesCard(count: _categories?.photoDishCount ?? 46, onTap: _openPhotoDishes),
      ],
    );
  }

  Widget _errorBox(BuildContext context, String message, VoidCallback onRetry) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Column(
      children: [
        Text(message, style: AppTextStyles.bodyOf(context), textAlign: TextAlign.center),
        const SizedBox(height: 10),
        OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    ),
  );

  Widget _foodList(BuildContext context, {required Widget header}) {
    Widget content;
    if (_loading) {
      content = const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
    } else if (_error != null) {
      content = _errorBox(context, _error!, _retry);
    } else if (_foods.isEmpty) {
      content = Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          _listing == _Listing.search ? 'No foods match "${_controller.text.trim()}".' : 'No foods here yet.',
          style: AppTextStyles.bodyOf(context),
        ),
      );
    } else {
      content = ListView.separated(
        shrinkWrap: widget.shrinkWrap,
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: _foods.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) => FoodResultTile(food: _foods[i], onTap: () => _pick(_foods[i])),
      );
    }
    return Column(
      mainAxisSize: widget.shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        const SizedBox(height: 8),
        if (widget.shrinkWrap || _loading || _error != null || _foods.isEmpty) content else Expanded(child: content),
      ],
    );
  }
}

/// Icon and colours of each category's tile (the design's warm / green / blue).
class _CategoryLook {
  const _CategoryLook(this.icon, this.tint, this.ink);
  final IconData icon;
  final Color tint;
  final Color ink;
}

const _warm = (Color(0xFFFEF3E2), Color(0xFFB45309));
const _green = (Color(0xFFE7F5EE), Color(0xFF12805C));
const _blue = (Color(0xFFE8F0FE), Color(0xFF1D4ED8));
const _grey = (Color(0xFFF3F4F6), Color(0xFF4B5563));

_CategoryLook _lookFor(String key) {
  final (icon, colors) = switch (key) {
    'rice' => (Icons.rice_bowl_outlined, _warm),
    'meat' => (Icons.kebab_dining_outlined, _warm),
    'veg' => (Icons.eco_outlined, _green),
    'lentils' => (Icons.soup_kitchen_outlined, _warm),
    'breads' => (Icons.bakery_dining_outlined, _warm),
    'sweets' => (Icons.icecream_outlined, _blue),
    'drinks' => (Icons.local_cafe_outlined, _blue),
    'fruits' => (Icons.spa_outlined, _green),
    'dairy' => (Icons.local_drink_outlined, _blue),
    'snacks' => (Icons.cookie_outlined, _warm),
    'chutney' => (Icons.blender_outlined, _green),
    _ => (Icons.grid_view_rounded, _grey),
  };
  return _CategoryLook(icon, colors.$1, colors.$2);
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.category, required this.onTap});

  final FoodCategory category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = _lookFor(category.key);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: AppColors.cardOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.borderOf(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('category-${category.key}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: dark ? look.ink.withValues(alpha: 0.22) : look.tint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(look.icon, size: 19, color: dark ? look.tint : look.ink),
              ),
              const Spacer(),
              Text(
                category.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimaryOf(context),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${category.count} foods',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondaryOf(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Photo dishes (46)": the dishes the camera knows, with the same portions.
class _PhotoDishesCard extends StatelessWidget {
  const _PhotoDishesCard({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.accentOf(context);
    return Material(
      color: accent.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('photo-dishes-card'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              Icon(Icons.photo_camera_outlined, color: accent, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Photo dishes ($count)',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: accent),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Same portions as the camera: pieces, katori or plate',
                      style: TextStyle(fontSize: 11.5, color: AppColors.textPrimaryOf(context)),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}

/// 2488 -> "2,488".
String _thousands(int n) {
  final s = n.toString();
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}

/// One search result: Roman Urdu name, English name, kcal per 100 g (per
/// glass, cup or roti for a drink or bread), and a "Photo dish" badge for the
/// 46 dishes that get the portion question.
class FoodResultTile extends StatelessWidget {
  const FoodResultTile({super.key, required this.food, required this.onTap});

  final ManualFood food;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final showEnglish = food.dishName.toLowerCase() != food.urduName.toLowerCase();
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
        decoration: BoxDecoration(
          color: AppColors.cardOf(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderOf(context)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    food.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  if (showEnglish)
                    Text(
                      food.dishName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
                    ),
                  const SizedBox(height: 3),
                  Text(
                    _kcalLine(food),
                    style: TextStyle(fontSize: 11.5, color: AppColors.textMutedOf(context)),
                  ),
                ],
              ),
            ),
            if (food.nutrixKey != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.accentOf(context).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.photo_camera_rounded, size: 12, color: AppColors.accentOf(context)),
                    const SizedBox(width: 4),
                    Text(
                      'Photo dish',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.accentOf(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(width: 4),
            Icon(Icons.add_circle_outline_rounded, color: AppColors.accentOf(context)),
          ],
        ),
      ),
    );
  }
}

/// "65 kcal / 100 g"; a drink or bread by its medium glass, cup or piece
/// ("168 kcal / glass", "81 kcal / roti").
String _kcalLine(ManualFood food) {
  final servings = food.servings;
  if (servings != null) return '${(food.calories * servings.medium / 100).round()} kcal / ${servings.container}';
  final pieces = food.pieces;
  if (pieces != null) return '${(food.calories * pieces.medium / 100).round()} kcal / ${pieces.word}';
  return '${_kcal(food.calories)} kcal / 100 g';
}

String _kcal(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
