import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../navigation/route_names.dart';
import '../providers/profile_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_bottom_nav.dart';
import 'history_screen.dart';
import 'log_screen.dart';
import 'nutribot_screen.dart';

class StatsEditScreen extends StatefulWidget {
  const StatsEditScreen({super.key});

  @override
  State<StatsEditScreen> createState() => _StatsEditScreenState();
}

class _StatsEditScreenState extends State<StatsEditScreen> {
  late double _heightCm;
  late double _weightKg;
  late double _targetWeightKg;

  @override
  void initState() {
    super.initState();
    final profile = context.read<ProfileProvider>().profile;
    _heightCm = profile.heightCm;
    _weightKg = profile.weightKg;
    _targetWeightKg = profile.targetWeightKg;
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, animation, __) => screen,
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  void _unitComingSoon(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Imperial units coming soon')),
    );
  }

  Future<void> _editValue({
    required String title,
    required double currentValue,
    required ValueChanged<double> onSaved,
  }) async {
    final controller = TextEditingController(text: currentValue.toString());
    final newValue = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          autofocus: true,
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
      setState(() => onSaved(newValue));
    }
  }

  void _save(BuildContext context) {
    context.read<ProfileProvider>().updateStats(
      heightCm: _heightCm,
      weightKg: _weightKg,
      targetWeightKg: _targetWeightKg,
    );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Looks good! Backend integration comes in Phase 4.')),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: FloatingActionButton(
        onPressed: () => _push(context, const LogScreen()),
        backgroundColor: AppColors.primary,
        shape: const CircleBorder(),
        child: const Icon(Icons.camera_alt_rounded, color: Colors.white),
      ),
      bottomNavigationBar: AppBottomNav(
        current: AppTab.profile,
        onHomeTap: () => Navigator.of(context).popUntil((route) => route.isFirst),
        onHistoryTap: () => _push(context, const HistoryScreen()),
        onNutriBotTap: () => _push(context, const NutriBotScreen()),
        onProfileTap: () =>
            Navigator.of(context).popUntil((route) => route.settings.name == profileRouteName),
      ),
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
                  ),
                  const Expanded(
                    child: Text(
                      'Edit Stats',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _save(context),
                    child: const Text(
                      'Save',
                      style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Update your measurements to keep your plan accurate.',
                style: AppTextStyles.body,
              ),
              const SizedBox(height: 20),
              _StatEditCard(
                label: 'Height',
                value: _heightCm,
                unit: 'cm',
                primaryUnitLabel: 'cm',
                secondaryUnitLabel: 'ft/in',
                onTapValue: () => _editValue(
                  title: 'Height (cm)',
                  currentValue: _heightCm,
                  onSaved: (v) => _heightCm = v,
                ),
                onTapSecondaryUnit: () => _unitComingSoon(context),
              ),
              const SizedBox(height: 16),
              _StatEditCard(
                label: 'Current Weight',
                value: _weightKg,
                unit: 'kg',
                primaryUnitLabel: 'kg',
                secondaryUnitLabel: 'lbs',
                onTapValue: () => _editValue(
                  title: 'Current Weight (kg)',
                  currentValue: _weightKg,
                  onSaved: (v) => _weightKg = v,
                ),
                onTapSecondaryUnit: () => _unitComingSoon(context),
              ),
              const SizedBox(height: 16),
              _StatEditCard(
                label: 'Target Weight',
                value: _targetWeightKg,
                unit: 'kg',
                primaryUnitLabel: 'kg',
                secondaryUnitLabel: 'lbs',
                onTapValue: () => _editValue(
                  title: 'Target Weight (kg)',
                  currentValue: _targetWeightKg,
                  onSaved: (v) => _targetWeightKg = v,
                ),
                onTapSecondaryUnit: () => _unitComingSoon(context),
              ),
              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                height: 140,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.primaryLight, Color(0xFFDCEEE4)],
                  ),
                ),
                child: Stack(
                  children: [
                    const Center(
                      child: Icon(Icons.straighten_rounded, color: AppColors.primary, size: 44),
                    ),
                    Positioned(
                      left: 16,
                      bottom: 14,
                      child: Text(
                        'Accuracy leads to better results.',
                        style: TextStyle(
                          color: AppColors.primaryDark,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 64), // clears the FAB/nav bar
            ],
          ),
        ),
      ),
    );
  }
}

class _StatEditCard extends StatelessWidget {
  const _StatEditCard({
    required this.label,
    required this.value,
    required this.unit,
    required this.primaryUnitLabel,
    required this.secondaryUnitLabel,
    required this.onTapValue,
    required this.onTapSecondaryUnit,
  });

  final String label;
  final double value;
  final String unit;
  final String primaryUnitLabel;
  final String secondaryUnitLabel;
  final VoidCallback onTapValue;
  final VoidCallback onTapSecondaryUnit;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        primaryUnitLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: onTapSecondaryUnit,
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        child: Text(
                          secondaryUnitLabel,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: onTapValue,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  value % 1 == 0 ? value.round().toString() : value.toString(),
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 8),
                Text(unit, style: const TextStyle(fontSize: 16, color: AppColors.textSecondary)),
                const Spacer(),
                const Icon(Icons.edit_rounded, color: AppColors.textMuted, size: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
