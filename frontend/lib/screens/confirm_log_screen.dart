import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/analysis_result.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Post-analysis confirm/edit screen — design/confirm and log.png.
/// Loaded with a dummy AnalysisResult shaped exactly like ml_service's
/// POST /analyze response; Phase 4 replaces the dummy source with the
/// real API call. "Confirm & Log" doesn't hit the backend yet (Phase 4
/// wires POST /api/meals or similar) — it just confirms locally.
class ConfirmLogScreen extends StatefulWidget {
  const ConfirmLogScreen({super.key, this.initialResult, this.imageBytes});

  /// Defaults to the dummy Chicken Biryani result if not provided (e.g.
  /// when opened directly for preview/testing purposes).
  final AnalysisResult? initialResult;

  /// The photo captured on the previous (real) capture step, if any.
  /// Falls back to a placeholder banner when null.
  final Uint8List? imageBytes;

  @override
  State<ConfirmLogScreen> createState() => _ConfirmLogScreenState();
}

// Keys match backend/models/MealLog.js's mealType enum.
const _mealTypes = {
  'breakfast': 'Breakfast',
  'lunch': 'Lunch',
  'dinner': 'Dinner',
  'snack': 'Snack',
};

class _ConfirmLogScreenState extends State<ConfirmLogScreen> {
  late PortionSize _portion;
  late AnalysisResult _result;
  String _mealType = 'dinner';
  double? _manualCalories;

  @override
  void initState() {
    super.initState();
    _result = widget.initialResult ?? biryaniPortionPresets[PortionSize.katori]!;
    _portion = PortionSize.katori;
  }

  void _onPortionChanged(PortionSize size) {
    final preset = biryaniPortionPresets[size];
    if (preset == null) return;
    setState(() {
      _portion = size;
      _result = preset;
      _manualCalories = null;
    });
  }

  Future<void> _editCalories() async {
    final controller = TextEditingController(
      text: (_manualCalories ?? _result.calories).round().toString(),
    );
    final newValue = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit calories'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(suffixText: 'kcal'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(double.tryParse(controller.text)),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (newValue != null && newValue > 0) {
      setState(() => _manualCalories = newValue);
    }
  }

  void _confirmAndLog() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Logged! Backend integration comes in Phase 4.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayName = dishDisplayNames[_result.dish] ?? _result.dish;
    final displayCalories = _manualCalories ?? _result.calories;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          SizedBox(
            height: 200,
            child: Stack(
              children: [
                if (widget.imageBytes != null)
                  Positioned.fill(
                    child: Image.memory(widget.imageBytes!, fit: BoxFit.cover),
                  )
                else
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [AppColors.primaryLight, Color(0xFFDCEEE4)],
                      ),
                    ),
                    child: const Center(
                      child: Icon(Icons.restaurant_rounded, color: AppColors.primary, size: 64),
                    ),
                  ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: _RoundIconButton(
                      icon: Icons.arrow_back_rounded,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Transform.translate(
              offset: const Offset(0, -20),
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(displayName, style: AppTextStyles.heading),
                                const SizedBox(height: 4),
                                Text(
                                  '${_result.confidence.round()}% Match',
                                  style: const TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _RoundIconButton(
                            icon: Icons.edit_rounded,
                            small: true,
                            onTap: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Dish correction comes in Phase 4.'),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        'MEAL TYPE',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final entry in _mealTypes.entries)
                            _MealTypeChip(
                              label: entry.value,
                              selected: _mealType == entry.key,
                              onTap: () => setState(() => _mealType = entry.key),
                            ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Visual Portion',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Flexible(
                            child: Text(
                              '${_portion.label} (${_portion.shortLabel})',
                              textAlign: TextAlign.end,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          activeTrackColor: AppColors.primary,
                          inactiveTrackColor: AppColors.border,
                          thumbColor: AppColors.primary,
                          overlayColor: AppColors.primary.withValues(alpha: 0.15),
                        ),
                        child: Slider(
                          value: PortionSize.values.indexOf(_portion).toDouble(),
                          min: 0,
                          max: 2,
                          divisions: 2,
                          onChanged: (value) => _onPortionChanged(PortionSize.values[value.round()]),
                        ),
                      ),
                      Row(
                        children: const [
                          Expanded(
                            child: _PortionLabel(icon: Icons.restaurant_rounded, label: '1 Spoon'),
                          ),
                          Expanded(
                            child: _PortionLabel(icon: Icons.rice_bowl_rounded, label: '1 Katori'),
                          ),
                          Expanded(
                            child: _PortionLabel(icon: Icons.local_dining_rounded, label: '1 Plate'),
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
                              'Total Nutrients Estimated',
                              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '${displayCalories.round()} kcal',
                                  style: const TextStyle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                _RoundIconButton(
                                  icon: Icons.edit_rounded,
                                  small: true,
                                  onTap: _editCalories,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                _MacroLabel(label: 'PROTEIN', value: '${_result.protein.round()}g'),
                                _MacroLabel(label: 'CARBS', value: '${_result.carbs.round()}g'),
                                _MacroLabel(label: 'FATS', value: '${_result.fats.round()}g'),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton(
                        onPressed: _confirmAndLog,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: const [
                            Icon(Icons.check_circle_outline_rounded, size: 20),
                            SizedBox(width: 8),
                            Text('Confirm & Log'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({required this.icon, required this.onTap, this.small = false});

  final IconData icon;
  final VoidCallback onTap;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final size = small ? 30.0 : 40.0;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.background,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 8),
          ],
        ),
        child: Icon(icon, color: AppColors.textPrimary, size: small ? 16 : 20),
      ),
    );
  }
}

class _MealTypeChip extends StatelessWidget {
  const _MealTypeChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _PortionLabel extends StatelessWidget {
  const _PortionLabel({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 18, color: AppColors.textMuted),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
      ],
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
