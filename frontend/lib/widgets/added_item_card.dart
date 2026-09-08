import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/dummy_food_data.dart';
import '../theme/app_colors.dart';
import 'meal_type_chip.dart';

/// One row in the Manual Log "Added Items" list — a picked food with a
/// Small / Medium / Large plate-size selector, an editable grams field,
/// its calories, and an ✕ remove button. All state lives in the parent
/// (the [CartLine]); this widget just reports edits back.
class AddedItemCard extends StatefulWidget {
  const AddedItemCard({
    super.key,
    required this.line,
    required this.onSizeSelected,
    required this.onGramsEdited,
    required this.onRemove,
  });

  final CartLine line;

  /// A plate-size chip was tapped — parent resets grams to that size.
  final ValueChanged<String> onSizeSelected;

  /// The grams field was edited to a valid number — parent stores it and
  /// re-classifies the plate size.
  final ValueChanged<int> onGramsEdited;

  final VoidCallback onRemove;

  @override
  State<AddedItemCard> createState() => _AddedItemCardState();
}

class _AddedItemCardState extends State<AddedItemCard> {
  late final TextEditingController _grams =
      TextEditingController(text: widget.line.grams.toString());

  @override
  void didUpdateWidget(AddedItemCard old) {
    super.didUpdateWidget(old);
    // Keep the field in sync when the parent changed grams itself (e.g. a
    // size chip tap). Don't stomp on what the user is typing when the
    // value already matches.
    if (widget.line.grams != int.tryParse(_grams.text)) {
      _grams.text = widget.line.grams.toString();
    }
  }

  @override
  void dispose() {
    _grams.dispose();
    super.dispose();
  }

  void _onGramsChanged(String raw) {
    final g = int.tryParse(raw.trim());
    if (g != null && g > 0 && g != widget.line.grams) {
      widget.onGramsEdited(g);
    }
  }

  @override
  Widget build(BuildContext context) {
    final line = widget.line;
    final food = line.food;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 12),
      decoration: BoxDecoration(
        color: AppColors.cardOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(food.emoji, style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      food.name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimaryOf(context),
                      ),
                    ),
                    Text(
                      '${line.calories} kcal',
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
                    ),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close_rounded, size: 18, color: AppColors.textMutedOf(context)),
                tooltip: 'Remove',
                onPressed: widget.onRemove,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final s in portionSizes)
                      MealTypeChip(
                        label: portionSizeLabels[s]!,
                        selected: line.size == s,
                        onTap: () => widget.onSizeSelected(s),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 78,
                child: TextField(
                  controller: _grams,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textInputAction: TextInputAction.done,
                  onChanged: _onGramsChanged,
                  onSubmitted: _onGramsChanged,
                  style: TextStyle(fontSize: 14, color: AppColors.textPrimaryOf(context)),
                  decoration: InputDecoration(
                    isDense: true,
                    suffixText: 'g',
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
