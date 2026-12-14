import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../navigation/route_names.dart';
import '../providers/dashboard_provider.dart';
import '../providers/profile_provider.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../services/user_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/health_metrics.dart';
import '../utils/units.dart';
import '../widgets/app_bottom_nav.dart';
import 'history_screen.dart';
import '../widgets/log_choice_sheet.dart';
import 'exercise_screen.dart';

class StatsEditScreen extends StatefulWidget {
  const StatsEditScreen({super.key, this.mealService, this.tokenStorage, this.userService});

  /// Forwarded to History/NutriBot (which eager-fetch on open), same
  /// reasoning as HomeScreen's own DI chain.
  final MealService? mealService;
  final TokenStorage? tokenStorage;

  /// Saves the stats, units and calorie goal to the account (injectable for
  /// tests).
  final UserService? userService;

  @override
  State<StatsEditScreen> createState() => _StatsEditScreenState();
}

class _StatsEditScreenState extends State<StatsEditScreen> {
  late double _heightCm;
  late double _weightKg;
  late double _targetWeightKg;

  // Start in the units the user picked (Setup / Profile -> Units). Target
  // weight always uses the same unit as current weight.
  late bool _heightImperial;
  late bool _weightImperial;

  bool _isSaving = false;

  late final UserService _userService = widget.userService ?? UserService();
  late final TokenStorage _tokenStorage = widget.tokenStorage ?? SecureTokenStorage();

  // Demographics needed for the auto calorie-goal calculation — not
  // editable on this screen (User Setup collects them), just read once.
  late final int _age;
  late final String _gender;
  late final ActivityLevel _activityLevel;
  late final String _goal;
  late bool _useCustomCalorieGoal;
  double? _customCalorieGoalKcal;

  static const _cmPerInch = 2.54;
  static const _kgPerLb = 0.45359237;
  static const _minHeightCm = 50.0; // no upper bound — heights vary widely
  static const _minWeightKg = 20.0;
  static const _maxWeightKg = 300.0;

  @override
  void initState() {
    super.initState();
    final profile = context.read<ProfileProvider>().profile;
    _heightCm = profile.heightCm;
    _weightKg = profile.weightKg;
    _targetWeightKg = profile.targetWeightKg;
    _heightImperial = profile.heightUnit == HeightUnit.ftIn;
    _weightImperial = profile.weightUnit == WeightUnit.lb;
    _age = profile.age;
    _gender = profile.gender;
    _activityLevel = activityLevelFromStorage(profile.activityLevel);
    _goal = profile.goal;
    _useCustomCalorieGoal = profile.useCustomCalorieGoal;
    _customCalorieGoalKcal = profile.customCalorieGoalKcal;
  }

  /// Live Mifflin-St Jeor estimate using the height/weight/target-weight
  /// currently being edited (not necessarily saved yet) — the deficit/
  /// surplus scales with how far apart current and target weight are.
  double get _autoCalorieGoal => calculateCalorieGoal(
    heightCm: _heightCm,
    weightKg: _weightKg,
    targetWeightKg: _targetWeightKg,
    age: _age,
    gender: _gender,
    goal: _goal,
    activityLevel: _activityLevel,
  );

  double get _effectiveCalorieGoal =>
      _useCustomCalorieGoal ? (_customCalorieGoalKcal ?? _autoCalorieGoal) : _autoCalorieGoal;

  void _toggleCalorieGoalMode(bool useCustom) {
    setState(() {
      if (useCustom) {
        _customCalorieGoalKcal ??= _autoCalorieGoal;
      }
      _useCustomCalorieGoal = useCustom;
    });
  }

  Future<void> _editCalorieGoal() => _editValue(
    title: 'Daily Calorie Goal (kcal)',
    currentValue: _customCalorieGoalKcal ?? _autoCalorieGoal,
    min: minCalorieGoal,
    max: maxCalorieGoal,
    rangeUnitLabel: 'kcal',
    onSaved: (v) => _customCalorieGoalKcal = v,
  );

  String _formatNumber(double value) =>
      value % 1 == 0 ? value.round().toString() : value.toStringAsFixed(1);

  /// e.g. 175cm -> "5' 9"".
  String _heightImperialDisplay(double cm) {
    final totalInches = cm / _cmPerInch;
    var feet = (totalInches / 12).floor();
    var inches = (totalInches - feet * 12).round();
    if (inches == 12) {
      inches = 0;
      feet += 1;
    }
    return "$feet' $inches\"";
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

  Future<void> _editValue({
    required String title,
    required double currentValue,
    required double min,
    double? max, // null = no upper bound
    required String rangeUnitLabel,
    required ValueChanged<double> onSaved,
  }) async {
    final controller = TextEditingController(text: currentValue.toString());
    String? errorText;

    final newValue = await showDialog<double>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            autofocus: true,
            decoration: InputDecoration(errorText: errorText),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                final parsed = double.tryParse(controller.text.trim());
                if (parsed == null) {
                  setDialogState(() => errorText = 'Enter a valid number');
                  return;
                }
                if (parsed < min || (max != null && parsed > max)) {
                  setDialogState(
                    () => errorText = max == null
                        ? 'Should be at least ${min.round()} $rangeUnitLabel'
                        : 'Should be between ${min.round()}-${max.round()} $rangeUnitLabel',
                  );
                  return;
                }
                Navigator.of(dialogContext).pop(parsed);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (newValue != null) {
      setState(() => onSaved(newValue));
    }
  }

  Future<void> _editHeight() async {
    if (!_heightImperial) {
      await _editValue(
        title: 'Height (cm)',
        currentValue: _heightCm,
        min: _minHeightCm,
        rangeUnitLabel: 'cm',
        onSaved: (v) => _heightCm = v,
      );
      return;
    }

    final totalInches = _heightCm / _cmPerInch;
    final feetController = TextEditingController(text: (totalInches / 12).floor().toString());
    final inchesController = TextEditingController(
      text: (totalInches - (totalInches / 12).floor() * 12).toStringAsFixed(1),
    );
    String? errorText;

    final newCm = await showDialog<double>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Height (ft/in)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: feetController,
                      keyboardType: TextInputType.number,
                      autofocus: true,
                      decoration: const InputDecoration(labelText: 'Feet'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: inchesController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Inches'),
                    ),
                  ),
                ],
              ),
              if (errorText != null) ...[
                const SizedBox(height: 8),
                Text(errorText!, style: const TextStyle(color: AppColors.error, fontSize: 12.5)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                final feet = double.tryParse(feetController.text.trim());
                final inches = double.tryParse(inchesController.text.trim());
                if (feet == null || inches == null) {
                  setDialogState(() => errorText = 'Enter valid numbers');
                  return;
                }
                final cm = (feet * 12 + inches) * _cmPerInch;
                if (cm < _minHeightCm) {
                  setDialogState(
                    () => errorText =
                        'Should be at least ${_heightImperialDisplay(_minHeightCm).trim()}',
                  );
                  return;
                }
                Navigator.of(dialogContext).pop(cm);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (newCm != null) {
      setState(() => _heightCm = newCm);
    }
  }

  Future<void> _editWeight() => _editValue(
    title: _weightImperial ? 'Current Weight (lb)' : 'Current Weight (kg)',
    currentValue: _weightImperial ? _weightKg / _kgPerLb : _weightKg,
    min: _weightImperial ? _minWeightKg / _kgPerLb : _minWeightKg,
    max: _weightImperial ? _maxWeightKg / _kgPerLb : _maxWeightKg,
    rangeUnitLabel: _weightImperial ? 'lb' : 'kg',
    onSaved: (v) => _weightKg = _weightImperial ? v * _kgPerLb : v,
  );

  Future<void> _editTargetWeight() => _editValue(
    title: _weightImperial ? 'Target Weight (lb)' : 'Target Weight (kg)',
    currentValue: _weightImperial ? _targetWeightKg / _kgPerLb : _targetWeightKg,
    min: _weightImperial ? _minWeightKg / _kgPerLb : _minWeightKg,
    max: _weightImperial ? _maxWeightKg / _kgPerLb : _maxWeightKg,
    rangeUnitLabel: _weightImperial ? 'lb' : 'kg',
    onSaved: (v) => _targetWeightKg = _weightImperial ? v * _kgPerLb : v,
  );

  /// Saves to the account first; the screen only closes once that worked,
  /// so a failed save never shows numbers the account doesn't have.
  Future<void> _save() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final token = await _tokenStorage.readToken();
      if (token == null) throw const AuthException('Please log in again.');
      final saved = await _userService.updateStats(
        token: token,
        height: _heightCm,
        weight: _weightKg,
        targetWeight: _targetWeightKg,
        heightUnit: _heightImperial ? HeightUnit.ftIn : HeightUnit.cm,
        weightUnit: _weightImperial ? WeightUnit.lb : WeightUnit.kg,
        customCalorieGoal: _useCustomCalorieGoal ? _effectiveCalorieGoal.round() : null,
      );
      if (!mounted) return;
      context.read<ProfileProvider>().applyBackendProfile(saved);
      context.read<DashboardProvider>().setCalorieGoal(_effectiveCalorieGoal.round());
      messenger.showSnackBar(const SnackBar(content: Text('Your stats are saved.')));
      Navigator.of(context).pop();
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      messenger.showSnackBar(SnackBar(content: Text("Couldn't save your stats. ${e.message}")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: const LogChoiceFab(),
      bottomNavigationBar: AppBottomNav(
        current: AppTab.profile,
        onHomeTap: () => Navigator.of(context).popUntil((route) => route.isFirst),
        onHistoryTap: () => _push(
          context,
          HistoryScreen(mealService: widget.mealService, tokenStorage: widget.tokenStorage),
        ),
        onExerciseTap: () => _push(
          context,
          ExerciseScreen(mealService: widget.mealService, tokenStorage: widget.tokenStorage),
        ),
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
                    icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimaryOf(context)),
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
                    key: const Key('save-stats'),
                    onPressed: _isSaving ? null : _save,
                    child: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                          )
                        : const Text(
                            'Save',
                            style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700),
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Update your measurements to keep your plan accurate.',
                style: AppTextStyles.bodyOf(context),
              ),
              const SizedBox(height: 20),
              _StatEditCard(
                label: 'Height',
                displayValue: _heightImperial
                    ? _heightImperialDisplay(_heightCm)
                    : _formatNumber(_heightCm),
                unit: _heightImperial ? '' : 'cm',
                primaryUnitLabel: 'cm',
                secondaryUnitLabel: 'ft/in',
                isImperial: _heightImperial,
                onTapValue: _editHeight,
                onToggleUnit: (imperial) => setState(() => _heightImperial = imperial),
              ),
              const SizedBox(height: 16),
              _StatEditCard(
                label: 'Current Weight',
                displayValue: _formatNumber(
                  _weightImperial ? _weightKg / _kgPerLb : _weightKg,
                ),
                unit: _weightImperial ? 'lbs' : 'kg',
                primaryUnitLabel: 'kg',
                secondaryUnitLabel: 'lbs',
                isImperial: _weightImperial,
                onTapValue: _editWeight,
                onToggleUnit: (imperial) => setState(() => _weightImperial = imperial),
              ),
              const SizedBox(height: 16),
              _StatEditCard(
                label: 'Target Weight',
                displayValue: _formatNumber(
                  _weightImperial ? _targetWeightKg / _kgPerLb : _targetWeightKg,
                ),
                unit: _weightImperial ? 'lbs' : 'kg',
                primaryUnitLabel: 'kg',
                secondaryUnitLabel: 'lbs',
                isImperial: _weightImperial,
                onTapValue: _editTargetWeight,
                onToggleUnit: (imperial) => setState(() => _weightImperial = imperial),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.cardOf(context),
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
                        Flexible(
                          child: Text(
                            'Daily Calorie Goal',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimaryOf(context),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceOf(context),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: [
                              _UnitSegment(
                                label: 'AUTO',
                                selected: !_useCustomCalorieGoal,
                                onTap: () => _toggleCalorieGoalMode(false),
                              ),
                              _UnitSegment(
                                label: 'CUSTOM',
                                selected: _useCustomCalorieGoal,
                                onTap: () => _toggleCalorieGoalMode(true),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_useCustomCalorieGoal)
                      InkWell(
                        onTap: _editCalorieGoal,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              '${_effectiveCalorieGoal.round()}',
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'kcal',
                              style: TextStyle(fontSize: 16, color: AppColors.textSecondaryOf(context)),
                            ),
                            const Spacer(),
                            Icon(Icons.edit_rounded, color: AppColors.textMutedOf(context), size: 18),
                          ],
                        ),
                      )
                    else ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            '${_autoCalorieGoal.round()}',
                            style: const TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'kcal',
                            style: TextStyle(fontSize: 16, color: AppColors.textSecondaryOf(context)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Auto-calculated from your height, weight, age and goal.',
                        style: TextStyle(fontSize: 11.5, color: AppColors.textMutedOf(context)),
                      ),
                    ],
                  ],
                ),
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
    required this.displayValue,
    required this.unit,
    required this.primaryUnitLabel,
    required this.secondaryUnitLabel,
    required this.isImperial,
    required this.onTapValue,
    required this.onToggleUnit,
  });

  final String label;
  final String displayValue;
  final String unit;
  final String primaryUnitLabel;
  final String secondaryUnitLabel;
  final bool isImperial;
  final VoidCallback onTapValue;
  final ValueChanged<bool> onToggleUnit;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.cardOf(context),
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
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimaryOf(context),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppColors.surfaceOf(context),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    _UnitSegment(
                      label: primaryUnitLabel,
                      selected: !isImperial,
                      onTap: () => onToggleUnit(false),
                    ),
                    _UnitSegment(
                      label: secondaryUnitLabel,
                      selected: isImperial,
                      onTap: () => onToggleUnit(true),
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
                  displayValue,
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 8),
                if (unit.isNotEmpty)
                  Text(unit, style: TextStyle(fontSize: 16, color: AppColors.textSecondaryOf(context))),
                const Spacer(),
                Icon(Icons.edit_rounded, color: AppColors.textMutedOf(context), size: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UnitSegment extends StatelessWidget {
  const _UnitSegment({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : AppColors.textSecondaryOf(context),
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
