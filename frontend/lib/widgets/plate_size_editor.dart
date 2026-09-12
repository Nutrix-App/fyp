import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../utils/plate_size.dart';
import 'meal_type_chip.dart';

/// Small/Medium/Large plate-size chips + an editable grams field (direct
/// tap-to-edit, plus +/- stepper buttons) — Confirm & Log's version of
/// Manual Log's `AddedItemCard` grams-editor, same interaction pattern
/// (`MealTypeChip` size-chips + a debounced numeric `TextField`), just not
/// tied to `CartLine`/`DummyFood`. All state (the actual grams/size) lives
/// in the parent; this widget only reports edits back via callbacks.
class PlateSizeEditor extends StatefulWidget {
  const PlateSizeEditor({
    super.key,
    required this.grams,
    required this.selectedSize,
    required this.onSizeSelected,
    required this.onGramsEdited,
    this.step = 10,
  });

  final int grams;

  /// 'small' | 'medium' | 'large' — the parent decides this (from the
  /// backend's `portion_size`, a chip tap, or `plateFitForGrams()`
  /// re-classifying a manual grams edit).
  final String selectedSize;

  /// A plate-size chip was tapped.
  final ValueChanged<String> onSizeSelected;

  /// The grams field (or a stepper button) produced a new, valid,
  /// positive grams value.
  final ValueChanged<int> onGramsEdited;

  /// Grams change per +/- tap.
  final int step;

  @override
  State<PlateSizeEditor> createState() => _PlateSizeEditorState();
}

class _PlateSizeEditorState extends State<PlateSizeEditor> {
  late final TextEditingController _controller = TextEditingController(text: widget.grams.toString());

  @override
  void didUpdateWidget(PlateSizeEditor old) {
    super.didUpdateWidget(old);
    // Keep the field in sync when the parent changed grams itself (a size
    // chip tap, or a stepper tap) — don't stomp on in-progress typing when
    // the value already matches.
    if (widget.grams != int.tryParse(_controller.text)) {
      _controller.text = widget.grams.toString();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onFieldChanged(String raw) {
    final g = int.tryParse(raw.trim());
    if (g != null && g > 0 && g != widget.grams) {
      widget.onGramsEdited(g);
    }
  }

  void _onStep(int delta) {
    final next = widget.grams + delta;
    if (next > 0) widget.onGramsEdited(next);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final size in plateSizes)
              MealTypeChip(
                label: plateSizeLabels[size]!,
                selected: widget.selectedSize == size,
                onTap: () => widget.onSizeSelected(size),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _StepButton(
              icon: Icons.remove_rounded,
              tooltip: 'Decrease',
              onTap: () => _onStep(-widget.step),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _controller,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textAlign: TextAlign.center,
                textInputAction: TextInputAction.done,
                onChanged: _onFieldChanged,
                onSubmitted: _onFieldChanged,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimaryOf(context),
                ),
                decoration: InputDecoration(
                  isDense: true,
                  suffixText: 'g',
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            _StepButton(
              icon: Icons.add_rounded,
              tooltip: 'Increase',
              onTap: () => _onStep(widget.step),
            ),
          ],
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.surfaceOf(context),
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.borderOf(context)),
          ),
          child: Icon(icon, size: 18, color: AppColors.textPrimaryOf(context)),
        ),
      ),
    );
  }
}
