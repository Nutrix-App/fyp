import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/units.dart';

/// Profile -> Units: pick how height and weight are shown. Returns the new
/// pair, or `null` if the sheet was closed without saving.
Future<(HeightUnit, WeightUnit)?> showUnitsSheet(
  BuildContext context, {
  required HeightUnit heightUnit,
  required WeightUnit weightUnit,
}) {
  return showModalBottomSheet<(HeightUnit, WeightUnit)>(
    context: context,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _UnitsSheet(heightUnit: heightUnit, weightUnit: weightUnit),
  );
}

class _UnitsSheet extends StatefulWidget {
  const _UnitsSheet({required this.heightUnit, required this.weightUnit});

  final HeightUnit heightUnit;
  final WeightUnit weightUnit;

  @override
  State<_UnitsSheet> createState() => _UnitsSheetState();
}

class _UnitsSheetState extends State<_UnitsSheet> {
  late HeightUnit _height = widget.heightUnit;
  late WeightUnit _weight = widget.weightUnit;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Units', style: AppTextStyles.headingOf(context)),
            const SizedBox(height: 4),
            Text(
              'How your height and weight are shown in the app and in your reports.',
              style: AppTextStyles.bodyOf(context),
            ),
            const SizedBox(height: 20),
            _UnitRow<HeightUnit>(
              label: 'Height',
              values: HeightUnit.values,
              selected: _height,
              labelOf: (u) => u.label,
              keyOf: (u) => Key('height-unit-${u.apiValue}'),
              onSelected: (u) => setState(() => _height = u),
            ),
            const SizedBox(height: 14),
            _UnitRow<WeightUnit>(
              label: 'Weight',
              values: WeightUnit.values,
              selected: _weight,
              labelOf: (u) => u.label,
              keyOf: (u) => Key('weight-unit-${u.apiValue}'),
              onSelected: (u) => setState(() => _weight = u),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              key: const Key('save-units'),
              onPressed: () => Navigator.of(context).pop((_height, _weight)),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnitRow<T> extends StatelessWidget {
  const _UnitRow({
    required this.label,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.keyOf,
    required this.onSelected,
  });

  final String label;
  final List<T> values;
  final T selected;
  final String Function(T) labelOf;
  final Key Function(T) keyOf;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimaryOf(context)),
          ),
        ),
        for (final value in values)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: ChoiceChip(
              key: keyOf(value),
              label: Text(labelOf(value)),
              selected: value == selected,
              selectedColor: AppColors.accentOf(context),
              labelStyle: TextStyle(
                fontWeight: FontWeight.w700,
                color: value == selected ? Colors.white : AppColors.textSecondaryOf(context),
              ),
              showCheckmark: false,
              onSelected: (_) => onSelected(value),
            ),
          ),
      ],
    );
  }
}
