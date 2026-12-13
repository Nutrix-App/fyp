import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/analysis_result.dart';
import '../models/manual_food.dart';
import '../theme/app_colors.dart';
import 'meal_type_chip.dart';
import 'portion_question.dart';

/// One food in a manual meal (Manual Log's "Added Items", Confirm & Log's
/// manually added extras).
///
/// - A photo dish (one of the 46) asks the same portion question as the
///   photo path (pieces / katori-or-plate / chamach), so the same answer
///   gives the same grams and calories.
/// - Any other food takes grams: a field plus quick chips (50-250 g).
///
/// State lives in the [ManualLogLine]; this widget reports edits back.
class AddedItemCard extends StatefulWidget {
  const AddedItemCard({
    super.key,
    required this.line,
    required this.onAnswerChanged,
    required this.onGramsChanged,
    required this.onRemove,
  });

  final ManualLogLine line;

  /// Photo dish: the portion answer changed.
  final ValueChanged<PortionAnswer> onAnswerChanged;

  /// Plain food: grams changed (typed, or a quick chip).
  final ValueChanged<double> onGramsChanged;

  final VoidCallback onRemove;

  @override
  State<AddedItemCard> createState() => _AddedItemCardState();
}

class _AddedItemCardState extends State<AddedItemCard> {
  late final TextEditingController _grams = TextEditingController(text: _format(widget.line.grams));

  @override
  void didUpdateWidget(AddedItemCard old) {
    super.didUpdateWidget(old);
    // Follow grams set by the parent (a quick chip), but don't overwrite
    // what the user is typing when it already matches.
    if (widget.line.grams != double.tryParse(_grams.text)) {
      _grams.text = _format(widget.line.grams);
    }
  }

  @override
  void dispose() {
    _grams.dispose();
    super.dispose();
  }

  void _onTyped(String raw) {
    final g = double.tryParse(raw.trim());
    if (g != null && g > 0 && g != widget.line.grams) widget.onGramsChanged(g);
  }

  @override
  Widget build(BuildContext context) {
    final line = widget.line;
    final food = line.food;
    final dish = food.photoDish;
    final nutrition = line.nutrition;
    final showEnglish = food.dishName.toLowerCase() != food.title.toLowerCase();

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 14),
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      food.title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimaryOf(context),
                      ),
                    ),
                    if (showEnglish)
                      Text(
                        food.dishName,
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
                      ),
                    Text(
                      '${_format(line.grams)} g · ${_format(nutrition.calories)} kcal',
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
          const SizedBox(height: 10),
          if (dish != null && line.answer != null)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: PortionQuestion(
                dish: dish,
                answer: line.answer!,
                grams: line.grams,
                calories: nutrition.calories,
                onAnswerChanged: widget.onAnswerChanged,
                onContainerChanged: (container) {
                  if (container == line.answer!.unit) return;
                  widget.onAnswerChanged(dish.suggest('medium', container: container));
                },
              ),
            )
          else
            _gramsEditor(context, line),
        ],
      ),
    );
  }

  Widget _gramsEditor(BuildContext context, ManualLogLine line) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Kitne grams?',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimaryOf(context),
              ),
            ),
            const Spacer(),
            SizedBox(
              width: 92,
              child: TextField(
                key: const ValueKey('manual-grams-field'),
                controller: _grams,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                textInputAction: TextInputAction.done,
                onChanged: _onTyped,
                onSubmitted: _onTyped,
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
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final g in kManualGramChoices)
              MealTypeChip(
                label: '${_format(g)} g',
                selected: line.grams == g,
                onTap: () => widget.onGramsChanged(g),
              ),
          ],
        ),
      ],
    );
  }
}

String _format(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
