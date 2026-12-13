import 'dart:async';

import 'package:flutter/material.dart';

import '../models/manual_food.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/food_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'app_text_field.dart';

/// Search box + results for the manual-logging food list (2,488 foods,
/// English or Roman Urdu names). Used by Manual Log and by Confirm & Log's
/// "+ Add More Food -> Log Manually". With an empty box it lists the 46
/// photo dishes. Calls [onPick] with the tapped food.
class FoodSearchPanel extends StatefulWidget {
  const FoodSearchPanel({
    super.key,
    required this.onPick,
    required this.foodService,
    required this.tokenStorage,
    this.autofocus = false,
    this.shrinkWrap = false,
  });

  final ValueChanged<ManualFood> onPick;
  final FoodService foodService;
  final TokenStorage tokenStorage;
  final bool autofocus;

  /// True inside a bottom sheet (the list sizes to its content).
  final bool shrinkWrap;

  @override
  State<FoodSearchPanel> createState() => _FoodSearchPanelState();
}

class _FoodSearchPanelState extends State<FoodSearchPanel> {
  static const _debounce = Duration(milliseconds: 300);

  final _controller = TextEditingController();
  Timer? _timer;
  List<ManualFood> _foods = const [];
  bool _loading = true;
  String? _error;
  int _request = 0; // ignores answers to superseded searches

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _timer?.cancel();
    _timer = Timer(_debounce, () => _search(text.trim()));
  }

  Future<void> _search(String query) async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final token = await widget.tokenStorage.readToken();
      if (token == null) throw const AuthException('Please log in again.');
      final foods = await widget.foodService.search(token: token, query: query);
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

  @override
  Widget build(BuildContext context) {
    final query = _controller.text.trim();
    return Column(
      mainAxisSize: widget.shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTextField(
          controller: _controller,
          hint: 'Search food (English or Roman Urdu)...',
          textInputAction: TextInputAction.search,
          autofocus: widget.autofocus,
          onChanged: _onChanged,
          suffixIcon: Icon(Icons.search_rounded, color: AppColors.textMutedOf(context)),
        ),
        const SizedBox(height: 14),
        Text(
          query.isEmpty ? 'PHOTO DISHES' : 'RESULTS',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondaryOf(context),
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 8),
        if (widget.shrinkWrap) _results(context) else Expanded(child: _results(context)),
      ],
    );
  }

  Widget _results(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            Text(_error!, style: AppTextStyles.bodyOf(context), textAlign: TextAlign.center),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () => _search(_controller.text.trim()),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }
    if (_foods.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text('No foods match "${_controller.text.trim()}".', style: AppTextStyles.bodyOf(context)),
      );
    }
    return ListView.separated(
      shrinkWrap: widget.shrinkWrap,
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: _foods.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) => FoodResultTile(food: _foods[i], onTap: () => widget.onPick(_foods[i])),
    );
  }
}

/// One search result: Roman Urdu name, English name, kcal per 100 g, and a
/// "Photo dish" badge for the 46 dishes that get the portion question.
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
                    '${_kcal(food.calories)} kcal / 100 g',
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

String _kcal(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
