import 'package:flutter/material.dart';

import '../models/analysis_result.dart';
import '../theme/app_colors.dart';
import 'meal_type_chip.dart';

/// The portion question on Confirm & Log (Part C2 of the 47-class prompt).
///
/// - `pieces` dishes: "Kitne pieces?" — a stepper, ½ to 10 in steps of ½.
/// - `katori` dishes: "Katori ya Plate?" toggle, then the amount
///   (katori ½ / 1 / 1½ / 2, plate ¼ / ½ / ¾ / poori).
/// - `chamach` dishes: "Kitne chamach?" — 1 to 6.
///
/// [answer] arrives pre-selected (the photo's suggestion); [grams] and
/// [calories] are shown live under the question.
class PortionQuestion extends StatelessWidget {
  const PortionQuestion({
    super.key,
    required this.dish,
    required this.answer,
    required this.grams,
    required this.calories,
    required this.onAnswerChanged,
    required this.onContainerChanged,
  });

  final DishNutritionPer100g dish;
  final PortionAnswer answer;
  final double grams;
  final double calories;
  final ValueChanged<PortionAnswer> onAnswerChanged;

  /// Katori/plate toggle — the screen re-applies the photo's tier in the
  /// new container.
  final ValueChanged<PortionUnit> onContainerChanged;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    switch (answer.unit) {
      case PortionUnit.piece:
        children
          ..add(_QuestionLabel('Kitne pieces?'))
          ..add(const SizedBox(height: 10))
          ..add(_PieceStepper(answer: answer, onChanged: onAnswerChanged));
      case PortionUnit.chamach:
        children
          ..add(_QuestionLabel('Kitne chamach?'))
          ..add(const SizedBox(height: 10))
          ..add(_AmountChips(answer: answer, onChanged: onAnswerChanged));
      case PortionUnit.katori:
      case PortionUnit.plate:
        children
          ..add(_QuestionLabel('Katori ya Plate?'))
          ..add(const SizedBox(height: 10))
          ..add(
            Row(
              children: [
                Expanded(
                  child: _ContainerOption(
                    key: const ValueKey('container-katori'),
                    icon: Icons.ramen_dining_rounded,
                    label: 'Katori',
                    selected: answer.unit == PortionUnit.katori,
                    onTap: () => onContainerChanged(PortionUnit.katori),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ContainerOption(
                    key: const ValueKey('container-plate'),
                    icon: Icons.dinner_dining_rounded,
                    label: 'Plate',
                    selected: answer.unit == PortionUnit.plate,
                    onTap: () => onContainerChanged(PortionUnit.plate),
                  ),
                ),
              ],
            ),
          )
          ..add(const SizedBox(height: 14))
          ..add(
            _QuestionLabel(answer.unit == PortionUnit.katori ? 'Kitni katori?' : 'Kitni plate?'),
          )
          ..add(const SizedBox(height: 10))
          ..add(_AmountChips(answer: answer, onChanged: onAnswerChanged));
    }

    children
      ..add(const SizedBox(height: 12))
      ..add(
        Text(
          '${answer.label} ≈ ${grams.round()}g · ${calories.round()} kcal',
          key: const ValueKey('portion-live-total'),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
          ),
        ),
      );

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }
}

class _QuestionLabel extends StatelessWidget {
  const _QuestionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.textSecondaryOf(context),
      ),
    );
  }
}

class _ContainerOption extends StatelessWidget {
  const _ContainerOption({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.accentOf(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.12) : AppColors.surfaceOf(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? accent : Colors.transparent, width: 1.5),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: selected ? accent : AppColors.textMutedOf(context)),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: selected ? accent : AppColors.textPrimaryOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AmountChips extends StatelessWidget {
  const _AmountChips({required this.answer, required this.onChanged});

  final PortionAnswer answer;
  final ValueChanged<PortionAnswer> onChanged;

  String _chipLabel(double amount) {
    if (answer.unit == PortionUnit.plate && amount == 1) return 'Poori';
    return formatPortionAmount(amount);
  }

  @override
  Widget build(BuildContext context) {
    final options = portionAmountOptions[answer.unit] ?? const <double>[];
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final amount in options)
          MealTypeChip(
            key: ValueKey('portion-amount-$amount'),
            label: _chipLabel(amount),
            selected: answer.amount == amount,
            onTap: () => onChanged(PortionAnswer(answer.unit, amount)),
          ),
      ],
    );
  }
}

class _PieceStepper extends StatelessWidget {
  const _PieceStepper({required this.answer, required this.onChanged});

  final PortionAnswer answer;
  final ValueChanged<PortionAnswer> onChanged;

  void _step(double delta) {
    final next = (answer.amount + delta).clamp(kMinPieces, kMaxPieces).toDouble();
    if (next != answer.amount) onChanged(PortionAnswer(PortionUnit.piece, next));
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _StepButton(
          key: const ValueKey('pieces-minus'),
          icon: Icons.remove_rounded,
          onTap: answer.amount > kMinPieces ? () => _step(-kPieceStep) : null,
        ),
        Container(
          width: 72,
          alignment: Alignment.center,
          child: Text(
            formatPortionAmount(answer.amount),
            key: const ValueKey('pieces-value'),
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimaryOf(context),
            ),
          ),
        ),
        _StepButton(
          key: const ValueKey('pieces-plus'),
          icon: Icons.add_rounded,
          onTap: answer.amount < kMaxPieces ? () => _step(kPieceStep) : null,
        ),
        const SizedBox(width: 12),
        Text(
          answer.amount == 1 ? 'piece' : 'pieces',
          style: TextStyle(fontSize: 13, color: AppColors.textSecondaryOf(context)),
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({super.key, required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: enabled ? AppColors.primary : AppColors.surfaceOf(context),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          size: 20,
          color: enabled ? Colors.white : AppColors.textMutedOf(context),
        ),
      ),
    );
  }
}
