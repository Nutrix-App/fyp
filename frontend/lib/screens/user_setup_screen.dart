import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../navigation/route_names.dart';
import '../providers/dashboard_provider.dart';
import '../providers/profile_provider.dart';
import '../providers/reminders_provider.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../utils/birthday.dart';
import '../widgets/date_of_birth_picker.dart';
import '../services/user_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/health_metrics.dart';
import '../utils/units.dart';
import '../widgets/app_text_field.dart';
import '../widgets/auth_error_banner.dart';
import '../widgets/loading_button_child.dart';
import '../widgets/selection_card.dart';
import '../widgets/setup_progress_header.dart';
import 'home_screen.dart';

/// User Setup flow: Identity -> Stats -> Goal (design/Setup_ Identity.png,
/// Setup_ Stats.png, Setup_ Goal.png). The 4th Figma step (Health Profile /
/// medical conditions) is intentionally excluded — CLAUDE.md scopes that
/// out for now ("koi medical condition/alert logic nahi abhi"), so the
/// progress header here reflects the real 3-step flow instead of Figma's
/// "Step X of 4".
class UserSetupScreen extends StatefulWidget {
  const UserSetupScreen({
    super.key,
    this.userService,
    this.tokenStorage,
    this.mealService,
    this.dateOfBirthPicker,
    this.savedProfile,
  });

  /// What the account already has (Splash passes it). Without it the screen
  /// loads it itself. Earlier answers are filled in and the flow starts at
  /// the first step that isn't finished.
  final UserProfileData? savedProfile;

  /// Injectable for tests — defaults to real [UserService]/
  /// [SecureTokenStorage]/[MealService] in production. Also forwarded to
  /// the [HomeScreen] this screen navigates to on success, so its own
  /// GET /api/users/me + GET /api/meals fetches use the same
  /// (test-controllable) instances.
  final UserService? userService;
  final TokenStorage? tokenStorage;
  final MealService? mealService;

  /// Date-of-birth picker; tests pass a fake (defaults to the calendar).
  final DateOfBirthPicker? dateOfBirthPicker;

  @override
  State<UserSetupScreen> createState() => _UserSetupScreenState();
}

const _totalSteps = 3;

class _UserSetupScreenState extends State<UserSetupScreen> {
  int _step = 1;

  final _identityFormKey = GlobalKey<FormState>();
  final _statsFormKey = GlobalKey<FormState>();
  final _goalFormKey = GlobalKey<FormState>();

  // Shows the picked date of birth ("14 Dec 2000"); [_dateOfBirth] holds it.
  final _dobController = TextEditingController();
  DateTime? _dateOfBirth;
  final _heightCmController = TextEditingController();
  final _feetController = TextEditingController();
  final _inchesController = TextEditingController();
  final _weightController = TextEditingController();
  final _targetWeightController = TextEditingController();

  String? _gender;
  ActivityLevel? _activityLevel;
  String? _goal;
  bool _showGenderError = false;
  bool _showActivityLevelError = false;
  bool _showGoalError = false;
  bool _useImperialHeight = false;
  bool _useImperialWeight = false;
  bool _isLoading = false;
  String? _errorMessage;

  /// Loading what an earlier, unfinished setup saved.
  bool _loadingSaved = true;

  /// Coming back to an unfinished setup: a note says so until it's done.
  bool _resumed = false;

  /// Saving a step ("Next Step") so nothing is lost if the app is closed.
  bool _savingStep = false;

  /// Notification permission already asked on this screen (asked once).
  bool _askedPermission = false;

  late final UserService _userService = widget.userService ?? UserService();
  late final TokenStorage _tokenStorage =
      widget.tokenStorage ?? SecureTokenStorage();
  late final MealService _mealService = widget.mealService ?? MealService();

  static const _cmPerInch = 2.54;
  static const _kgPerLb = 0.45359237;
  static const _minHeightCm = 50.0; // no upper bound — heights vary widely
  static const _minWeightKg = 20.0;
  static const _maxWeightKg = 300.0;

  /// e.g. 152.4cm -> "5'0"".
  static String _formatFeetInches(double cm) {
    final totalInches = cm / _cmPerInch;
    var feet = (totalInches / 12).floor();
    var inches = (totalInches - feet * 12).round();
    if (inches == 12) {
      inches = 0;
      feet += 1;
    }
    return "$feet'$inches\"";
  }

  /// Height in cm, converted from whichever unit is currently active.
  /// This is what gets sent to the backend (User.js's `height` field is
  /// always cm) regardless of what the user typed it in as.
  double get _heightCm {
    if (!_useImperialHeight) {
      return double.tryParse(_heightCmController.text.trim()) ?? 0;
    }
    final feet = double.tryParse(_feetController.text.trim()) ?? 0;
    final inches = double.tryParse(_inchesController.text.trim()) ?? 0;
    return (feet * 12 + inches) * _cmPerInch;
  }

  /// Weight in kg, converted from whichever unit is currently active.
  double get _weightKg {
    final raw = double.tryParse(_weightController.text.trim()) ?? 0;
    return _useImperialWeight ? raw * _kgPerLb : raw;
  }

  /// Target weight in kg, converted from whichever unit is currently active
  /// (shares the same kg/lb toggle as current weight — [_useImperialWeight]).
  double get _targetWeightKg {
    final raw = double.tryParse(_targetWeightController.text.trim()) ?? 0;
    return _useImperialWeight ? raw * _kgPerLb : raw;
  }

  static const _identityFieldCount = 2; // gender, date of birth
  static const _statsFieldCount = 3; // height, weight, activityLevel
  static const _goalFieldCount = 2; // goal, targetWeight
  static const _totalFieldCount =
      _identityFieldCount + _statsFieldCount + _goalFieldCount;

  @override
  void initState() {
    super.initState();
    // The progress bar reflects the true overall proportion of ALL steps'
    // fields filled in, so it needs to react to keystrokes, not just
    // setState calls the rest of the screen already triggers on selection
    // taps.
    for (final controller in [
      _dobController,
      _heightCmController,
      _feetController,
      _inchesController,
      _weightController,
      _targetWeightController,
    ]) {
      controller.addListener(_onFieldChanged);
    }
    final saved = widget.savedProfile;
    if (saved != null) {
      _applySaved(saved);
      _loadingSaved = false;
      _afterLoad();
    } else {
      _loadSaved();
    }
  }

  RemindersProvider? get _reminders {
    try {
      return context.read<RemindersProvider>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  /// Reads what the account already has (an earlier, unfinished setup).
  Future<void> _loadSaved() async {
    try {
      final token = await _tokenStorage.readToken();
      if (token != null) {
        final profile = await _userService.getMe(token: token);
        if (mounted) _applySaved(profile);
      }
    } catch (_) {
      // Offline or a server error: start with an empty form.
    }
    if (!mounted) return;
    setState(() => _loadingSaved = false);
    _afterLoad();
  }

  /// Setup isn't finished: if the user leaves now, a notification reminds
  /// them later (moved on each time they work on it).
  void _afterLoad() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_reminders?.remindToFinishSetup());
    });
  }

  static String _number(double value) =>
      value == value.roundToDouble() ? value.round().toString() : value.toStringAsFixed(1);

  /// Fills the form from [p] and opens the first step that isn't finished.
  void _applySaved(UserProfileData p) {
    _gender = p.gender;
    if (p.dateOfBirth != null) {
      _dateOfBirth = dateOnly(p.dateOfBirth!);
      _dobController.text = formatDateOfBirth(_dateOfBirth!);
    }
    _useImperialHeight = p.heightUnit == HeightUnit.ftIn;
    _useImperialWeight = p.weightUnit == WeightUnit.lb;
    final height = p.heightCm;
    if (height != null) {
      if (_useImperialHeight) {
        final totalInches = height / _cmPerInch;
        final feet = (totalInches / 12).floor();
        _feetController.text = feet.toString();
        _inchesController.text = (totalInches - feet * 12).toStringAsFixed(1);
      } else {
        _heightCmController.text = _number(height);
      }
    }
    String weightText(double kg) => _number(_useImperialWeight ? kg / _kgPerLb : kg);
    if (p.weightKg != null) _weightController.text = weightText(p.weightKg!);
    if (p.targetWeightKg != null) _targetWeightController.text = weightText(p.targetWeightKg!);
    _activityLevel = switch (p.activityLevel) {
      'sedentary' => ActivityLevel.sedentary,
      'light' => ActivityLevel.light,
      'moderate' => ActivityLevel.moderate,
      'active' => ActivityLevel.active,
      _ => null,
    };
    _goal = p.goal;

    final identityDone = _gender != null && _dateOfBirth != null;
    final statsDone = p.heightCm != null && p.weightKg != null && _activityLevel != null;
    _step = !identityDone ? 1 : (!statsDone ? 2 : 3);
    _resumed = [p.gender, p.dateOfBirth, p.heightCm, p.weightKg, p.activityLevel, p.goal, p.targetWeightKg]
        .any((v) => v != null);
  }

  /// Saves the answers of one step, so they are still there if the app is
  /// closed before the end. False (with a message) if that failed.
  Future<bool> _saveStep(Future<void> Function(String token) send) async {
    setState(() {
      _savingStep = true;
      _errorMessage = null;
    });
    try {
      final token = await _tokenStorage.readToken();
      if (token == null) throw const AuthException('Please log in again.');
      await send(token);
      return true;
    } on AuthException catch (e) {
      if (mounted) setState(() => _errorMessage = e.message);
      return false;
    } finally {
      if (mounted) setState(() => _savingStep = false);
    }
  }

  void _onFieldChanged() {
    if (mounted) setState(() {});
  }

  int get _identityFilledCount {
    var filled = 0;
    if (_gender != null) filled++;
    if (_dobController.text.trim().isNotEmpty) filled++;
    return filled;
  }

  int get _statsFilledCount {
    var filled = 0;
    final heightFilled = _useImperialHeight
        ? _feetController.text.trim().isNotEmpty ||
              _inchesController.text.trim().isNotEmpty
        : _heightCmController.text.trim().isNotEmpty;
    if (heightFilled) filled++;
    if (_weightController.text.trim().isNotEmpty) filled++;
    if (_activityLevel != null) filled++;
    return filled;
  }

  int get _goalFilledCount {
    var filled = 0;
    if (_goal != null) filled++;
    if (_targetWeightController.text.trim().isNotEmpty) filled++;
    return filled;
  }

  /// True overall progress across ALL 3 steps' fields combined — independent
  /// of which step the user is currently on.
  double get _overallProgress =>
      (_identityFilledCount + _statsFilledCount + _goalFilledCount) /
      _totalFieldCount;

  @override
  void dispose() {
    for (final controller in [
      _dobController,
      _heightCmController,
      _feetController,
      _inchesController,
      _weightController,
      _targetWeightController,
    ]) {
      controller.removeListener(_onFieldChanged);
    }
    _dobController.dispose();
    _heightCmController.dispose();
    _feetController.dispose();
    _inchesController.dispose();
    _weightController.dispose();
    _targetWeightController.dispose();
    super.dispose();
  }

  String? _validateDateOfBirth(String? _) => signupAgeError(_dateOfBirth, DateTime.now());

  int get _age => ageOn(_dateOfBirth!, DateTime.now());

  Future<void> _pickDateOfBirth() async {
    final picked = await (widget.dateOfBirthPicker ?? showDateOfBirthPicker)(context, _dateOfBirth);
    if (picked == null || !mounted) return;
    setState(() {
      _dateOfBirth = dateOnly(picked);
      _dobController.text = formatDateOfBirth(_dateOfBirth!);
    });
  }

  /// Range-checks the combined height (via [_heightCm], which already knows
  /// how to combine cm or feet+inches) — but only once every relevant field
  /// has something in it, so a still-empty sibling field (e.g. inches not
  /// typed yet) doesn't produce a premature/false out-of-range error.
  String? _heightRangeError() {
    if (_useImperialHeight) {
      if (_feetController.text.trim().isEmpty ||
          _inchesController.text.trim().isEmpty) {
        return null;
      }
    }
    if (_heightCm < _minHeightCm) {
      if (_useImperialHeight) {
        return 'Height should be at least ${_formatFeetInches(_minHeightCm)}';
      }
      return 'Height should be at least ${_minHeightCm.round()} cm';
    }
    return null;
  }

  String? _validateHeightCm(String? value) {
    if (value == null || value.trim().isEmpty) return 'Height is required';
    final height = double.tryParse(value.trim());
    if (height == null) return 'Enter a valid number';
    return _heightRangeError();
  }

  String? _validateFeet(String? value) {
    if (value == null || value.trim().isEmpty) return 'Required';
    final feet = double.tryParse(value.trim());
    if (feet == null) return 'Invalid';
    if (feet < 0) return 'Invalid';
    return _heightRangeError();
  }

  String? _validateInches(String? value) {
    if (value == null || value.trim().isEmpty) return 'Required';
    final inches = double.tryParse(value.trim());
    if (inches == null) return 'Invalid';
    if (inches < 0 || inches >= 12) return 'Under 12 inches';
    return _heightRangeError();
  }

  String? _validateWeight(String? value) {
    if (value == null || value.trim().isEmpty) return 'Weight is required';
    final weight = double.tryParse(value.trim());
    if (weight == null) return 'Enter a valid number';
    final weightKg = _useImperialWeight ? weight * _kgPerLb : weight;
    if (weightKg < _minWeightKg || weightKg > _maxWeightKg) {
      if (_useImperialWeight) {
        final minLb = (_minWeightKg / _kgPerLb).round();
        final maxLb = (_maxWeightKg / _kgPerLb).round();
        return 'Weight should be between $minLb-$maxLb lb';
      }
      return 'Weight should be between ${_minWeightKg.round()}-${_maxWeightKg.round()} kg';
    }
    return null;
  }

  String? _validateTargetWeight(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Target weight is required';
    }
    final weight = double.tryParse(value.trim());
    if (weight == null) return 'Enter a valid number';
    final weightKg = _useImperialWeight ? weight * _kgPerLb : weight;
    if (weightKg < _minWeightKg || weightKg > _maxWeightKg) {
      if (_useImperialWeight) {
        final minLb = (_minWeightKg / _kgPerLb).round();
        final maxLb = (_maxWeightKg / _kgPerLb).round();
        return 'Target weight should be between $minLb-$maxLb lb';
      }
      return 'Target weight should be between ${_minWeightKg.round()}-${_maxWeightKg.round()} kg';
    }
    // Losing or gaining: the target has to be below / above the weight now.
    final current = double.tryParse(_weightController.text.trim());
    if (current != null) {
      final now = '${_weightController.text.trim()} ${_useImperialWeight ? 'lb' : 'kg'}';
      if (_goal == 'lose_weight' && weight >= current) {
        return 'To lose weight, aim below your current weight ($now)';
      }
      if (_goal == 'gain_weight' && weight <= current) {
        return 'To gain weight, aim above your current weight ($now)';
      }
    }
    return null;
  }

  void _toggleHeightUnit(bool imperial) {
    if (imperial == _useImperialHeight) return;
    setState(() {
      if (imperial) {
        final cm = double.tryParse(_heightCmController.text.trim());
        if (cm != null) {
          final totalInches = cm / _cmPerInch;
          final feet = (totalInches / 12).floor();
          final inches = totalInches - feet * 12;
          _feetController.text = feet.toString();
          _inchesController.text = inches.toStringAsFixed(1);
        }
      } else {
        final feet = double.tryParse(_feetController.text.trim()) ?? 0;
        final inches = double.tryParse(_inchesController.text.trim()) ?? 0;
        if (_feetController.text.trim().isNotEmpty ||
            _inchesController.text.trim().isNotEmpty) {
          _heightCmController.text = ((feet * 12 + inches) * _cmPerInch)
              .toStringAsFixed(1);
        }
      }
      _useImperialHeight = imperial;
    });
  }

  void _toggleWeightUnit(bool imperial) {
    if (imperial == _useImperialWeight) return;
    setState(() {
      final raw = double.tryParse(_weightController.text.trim());
      if (raw != null) {
        final converted = imperial ? raw / _kgPerLb : raw * _kgPerLb;
        _weightController.text = converted.toStringAsFixed(1);
      }
      // Target weight shares this same toggle (Goal step), so convert it
      // too, else its number would suddenly mean something different.
      final rawTarget = double.tryParse(_targetWeightController.text.trim());
      if (rawTarget != null) {
        final convertedTarget = imperial
            ? rawTarget / _kgPerLb
            : rawTarget * _kgPerLb;
        _targetWeightController.text = convertedTarget.toStringAsFixed(1);
      }
      _useImperialWeight = imperial;
    });
  }

  Future<void> _onIdentityNext() async {
    final formValid = _identityFormKey.currentState!.validate();
    setState(() => _showGenderError = _gender == null);
    if (!formValid || _gender == null) return;

    final saved = await _saveStep(
      (token) => _userService.updateSetup(token: token, gender: _gender, dateOfBirth: _dateOfBirth),
    );
    if (!saved || !mounted) return;
    setState(() => _step = 2);
    // Asked once here, so the "finish your setup" reminder can ring.
    final ask = !_askedPermission;
    _askedPermission = true;
    unawaited(_reminders?.remindToFinishSetup(askPermission: ask));
  }

  Future<void> _onStatsNext() async {
    final formValid = _statsFormKey.currentState!.validate();
    setState(() => _showActivityLevelError = _activityLevel == null);
    if (!formValid || _activityLevel == null) return;

    final saved = await _saveStep(
      (token) => _userService.updateSetup(
        token: token,
        height: _heightCm,
        weight: _weightKg,
        activityLevel: _activityLevel!.storageValue,
        heightUnit: _useImperialHeight ? HeightUnit.ftIn : HeightUnit.cm,
        weightUnit: _useImperialWeight ? WeightUnit.lb : WeightUnit.kg,
      ),
    );
    if (!saved || !mounted) return;
    setState(() {
      _step = 3;
      // Maintaining: the target is the weight just given.
      if (_goal == 'maintain_weight') _targetWeightController.text = _weightController.text.trim();
    });
    unawaited(_reminders?.remindToFinishSetup());
  }

  void _chooseGoal(String goal) {
    setState(() {
      // Leaving Maintain: its target was the current weight, filled in for
      // the user; losing or gaining needs a target of their own.
      if (_goal == 'maintain_weight' && goal != 'maintain_weight') _targetWeightController.clear();
      _goal = goal;
      _showGoalError = false;
      // Maintain weight: the target is simply the current weight.
      if (goal == 'maintain_weight') _targetWeightController.text = _weightController.text.trim();
    });
  }

  Future<void> _onCompleteSetup() async {
    // Maintain: the target is always the weight given on the Stats step.
    if (_goal == 'maintain_weight') _targetWeightController.text = _weightController.text.trim();
    final formValid = _goalFormKey.currentState!.validate();
    setState(() => _showGoalError = _goal == null);
    if (!formValid || _goal == null) return;

    final age = _age;
    final dateOfBirth = _dateOfBirth!;
    final gender = _gender!;
    final activityLevel = _activityLevel!;
    final goal = _goal!;
    final targetWeightKg = _targetWeightKg;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final token = await _tokenStorage.readToken();
      if (token == null) {
        throw const AuthException('Please log in again.');
      }

      final saved = await _userService.updateSetup(
        token: token,
        gender: gender,
        dateOfBirth: dateOfBirth,
        height: _heightCm,
        weight: _weightKg,
        activityLevel: activityLevel.storageValue,
        goal: goal,
        targetWeight: targetWeightKg,
        // Remembered from now on (changeable later in Profile -> Units).
        heightUnit: _useImperialHeight ? HeightUnit.ftIn : HeightUnit.cm,
        weightUnit: _useImperialWeight ? WeightUnit.lb : WeightUnit.kg,
      );
      if (!mounted) return;

      // The values just sent are already what the backend echoes back —
      // apply them locally instead of re-parsing the response, so
      // Profile/Home Dashboard reflect what was just collected.
      context.read<ProfileProvider>()
        ..updateStats(
          heightCm: _heightCm,
          weightKg: _weightKg,
          targetWeightKg: targetWeightKg,
        )
        ..updateSetupInfo(
          gender: gender,
          age: age,
          dateOfBirth: dateOfBirth,
          activityLevel: activityLevel.storageValue,
          goal: goal,
        )
        ..setUnits(heightUnit: saved.heightUnit, weightUnit: saved.weightUnit);

      final calorieGoal = calculateCalorieGoal(
        heightCm: _heightCm,
        weightKg: _weightKg,
        targetWeightKg: targetWeightKg,
        age: age,
        gender: gender,
        goal: goal,
        activityLevel: activityLevel,
      );
      context.read<DashboardProvider>().setCalorieGoal(calorieGoal.round());

      // Setup is done: no "finish your setup" reminder.
      unawaited(context.read<RemindersProvider>().setupFinished());

      // The user just gave their date of birth: ask once for notification
      // permission and schedule the yearly birthday wish.
      unawaited(
        context.read<RemindersProvider>().syncBirthday(
          dateOfBirth: dateOfBirth,
          name: saved.name,
          askPermission: !_askedPermission,
        ),
      );

      // Home is about to become the navigator root — the floating NutriBot
      // bubble is post-auth only.
      chatBubbleVisible.value = true;
      Navigator.of(context).pushAndRemoveUntil(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 350),
          pageBuilder: (_, animation, __) => HomeScreen(
            userService: _userService,
            tokenStorage: _tokenStorage,
            mealService: _mealService,
          ),
          transitionsBuilder: (_, animation, __, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
        (route) => false,
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onBack() {
    if (_step > 1) {
      setState(() => _step -= 1);
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 1,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _step > 1) {
          setState(() => _step -= 1);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.scaffoldBg(context),
        body: SafeArea(
          child: Column(
            children: [
              // Some room above the header, so it isn't pressed against the
              // top of the screen (status bar / notch).
              Padding(
                padding: const EdgeInsets.only(top: 20),
                child: SetupProgressHeader(
                  step: _step,
                  totalSteps: _totalSteps,
                  overallProgress: _overallProgress,
                  // Nothing behind the first step: Signup/Login are not kept.
                  onBack: _step > 1 && !_loadingSaved ? _onBack : null,
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0.06, 0),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: _loadingSaved
                        ? const Padding(
                            key: ValueKey('loading-saved'),
                            padding: EdgeInsets.only(top: 80),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        : Column(
                            key: ValueKey('step-$_step'),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_resumed) const _UnfinishedSetupNote(),
                              switch (_step) {
                                1 => _buildIdentityStep(),
                                2 => _buildStatsStep(),
                                _ => _buildGoalStep(),
                              },
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIdentityStep() {
    return Form(
      key: _identityFormKey,
      child: Column(
        key: const ValueKey('identity-step'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Tell us about yourself', style: AppTextStyles.headingOf(context)),
          const SizedBox(height: 8),
          Text(
            'This helps us personalize your health journey.',
            style: AppTextStyles.bodyOf(context),
          ),
          const SizedBox(height: 24),
          Text(
            'GENDER',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondaryOf(context),
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SelectionCard(
                  icon: Icons.male_rounded,
                  title: 'Male',
                  selected: _gender == 'male',
                  onTap: () => setState(() {
                    _gender = 'male';
                    _showGenderError = false;
                  }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SelectionCard(
                  icon: Icons.female_rounded,
                  title: 'Female',
                  selected: _gender == 'female',
                  onTap: () => setState(() {
                    _gender = 'female';
                    _showGenderError = false;
                  }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SelectionCard(
                  icon: Icons.person_rounded,
                  title: 'Other',
                  selected: _gender == 'other',
                  onTap: () => setState(() {
                    _gender = 'other';
                    _showGenderError = false;
                  }),
                ),
              ),
            ],
          ),
          if (_showGenderError) ...[
            const SizedBox(height: 8),
            const Text(
              'Please select your gender',
              style: TextStyle(color: AppColors.error, fontSize: 12.5),
            ),
          ],
          const SizedBox(height: 24),
          AppTextField(
            key: const Key('date-of-birth-field'),
            label: 'DATE OF BIRTH',
            hint: 'Select your date of birth',
            controller: _dobController,
            readOnly: true,
            onTap: _pickDateOfBirth,
            suffixIcon: Icon(Icons.calendar_today_rounded, size: 18, color: AppColors.textMutedOf(context)),
            textInputAction: TextInputAction.done,
            autovalidateMode: AutovalidateMode.disabled,
            validator: _validateDateOfBirth,
          ),
          const SizedBox(height: 28),
          AuthErrorBanner(message: _errorMessage),
          ElevatedButton(
            onPressed: _savingStep ? null : _onIdentityNext,
            child: _savingStep ? const LoadingButtonChild(isLoading: true, child: SizedBox()) : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                Text('Next Step'),
                SizedBox(width: 8),
                Icon(Icons.arrow_forward_rounded, size: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsStep() {
    return Form(
      key: _statsFormKey,
      child: Column(
        key: const ValueKey('stats-step'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'What are your current stats?',
            style: AppTextStyles.headingOf(context),
          ),
          const SizedBox(height: 8),
          Text(
            'We use this to calculate your personalized daily calorie and nutrient targets.',
            style: AppTextStyles.bodyOf(context),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'HEIGHT',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondaryOf(context),
                  letterSpacing: 0.5,
                ),
              ),
              _UnitToggle(
                leftLabel: 'CM',
                rightLabel: 'FT/IN',
                isRightSelected: _useImperialHeight,
                onChanged: _toggleHeightUnit,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (!_useImperialHeight)
            AppTextField(
              hint: 'e.g. 175',
              suffixText: 'cm',
              controller: _heightCmController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.next,
              validator: _validateHeightCm,
            )
          else
            Row(
              // Tops level: an error under one box doesn't move the other.
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AppTextField(
                    hint: 'Feet',
                    suffixText: 'ft',
                    controller: _feetController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.next,
                    validator: _validateFeet,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppTextField(
                    hint: 'Inches',
                    suffixText: 'in',
                    controller: _inchesController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.next,
                    validator: _validateInches,
                  ),
                ),
              ],
            ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'WEIGHT',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondaryOf(context),
                  letterSpacing: 0.5,
                ),
              ),
              _UnitToggle(
                leftLabel: 'KG',
                rightLabel: 'LB',
                isRightSelected: _useImperialWeight,
                onChanged: _toggleWeightUnit,
              ),
            ],
          ),
          const SizedBox(height: 10),
          AppTextField(
            hint: _useImperialWeight ? 'e.g. 154' : 'e.g. 70',
            suffixText: _useImperialWeight ? 'lb' : 'kg',
            controller: _weightController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            validator: _validateWeight,
          ),
          const SizedBox(height: 20),
          Text(
            'ACTIVITY LEVEL',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondaryOf(context),
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SelectionCard(
                  icon: Icons.weekend_rounded,
                  title: 'Sedentary',
                  selected: _activityLevel == ActivityLevel.sedentary,
                  onTap: () => setState(() {
                    _activityLevel = ActivityLevel.sedentary;
                    _showActivityLevelError = false;
                  }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SelectionCard(
                  icon: Icons.directions_walk_rounded,
                  title: 'Light',
                  selected: _activityLevel == ActivityLevel.light,
                  onTap: () => setState(() {
                    _activityLevel = ActivityLevel.light;
                    _showActivityLevelError = false;
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SelectionCard(
                  icon: Icons.directions_run_rounded,
                  title: 'Moderate',
                  selected: _activityLevel == ActivityLevel.moderate,
                  onTap: () => setState(() {
                    _activityLevel = ActivityLevel.moderate;
                    _showActivityLevelError = false;
                  }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SelectionCard(
                  icon: Icons.bolt_rounded,
                  title: 'Active',
                  selected: _activityLevel == ActivityLevel.active,
                  onTap: () => setState(() {
                    _activityLevel = ActivityLevel.active;
                    _showActivityLevelError = false;
                  }),
                ),
              ),
            ],
          ),
          if (_showActivityLevelError) ...[
            const SizedBox(height: 8),
            const Text(
              'Please select your activity level',
              style: TextStyle(color: AppColors.error, fontSize: 12.5),
            ),
          ],
          const SizedBox(height: 28),
          AuthErrorBanner(message: _errorMessage),
          ElevatedButton(
            onPressed: _savingStep ? null : _onStatsNext,
            child: _savingStep ? const LoadingButtonChild(isLoading: true, child: SizedBox()) : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                Text('Next Step'),
                SizedBox(width: 8),
                Icon(Icons.arrow_forward_rounded, size: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGoalStep() {
    return Form(
      key: _goalFormKey,
      child: Column(
        key: const ValueKey('goal-step'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'What is your primary goal?',
            style: AppTextStyles.headingOf(context),
          ),
          const SizedBox(height: 8),
          Text(
            "We'll use this to tailor your daily nutritional targets and meal recommendations.",
            style: AppTextStyles.bodyOf(context),
          ),
          const SizedBox(height: 24),
          SelectionCard(
            icon: Icons.trending_down_rounded,
            title: 'Lose Weight',
            subtitle: 'Burn fat and improve metabolic health',
            selected: _goal == 'lose_weight',
            onTap: () => _chooseGoal('lose_weight'),
          ),
          const SizedBox(height: 12),
          SelectionCard(
            icon: Icons.balance_rounded,
            title: 'Maintain Weight',
            subtitle: 'Optimize energy levels and stay fit',
            selected: _goal == 'maintain_weight',
            onTap: () => _chooseGoal('maintain_weight'),
          ),
          const SizedBox(height: 12),
          SelectionCard(
            icon: Icons.fitness_center_rounded,
            title: 'Gain Weight',
            subtitle: 'Build muscle mass and strength',
            selected: _goal == 'gain_weight',
            onTap: () => _chooseGoal('gain_weight'),
          ),
          if (_showGoalError) ...[
            const SizedBox(height: 8),
            const Text(
              'Please select a goal',
              style: TextStyle(color: AppColors.error, fontSize: 12.5),
            ),
          ],
          // Maintain: the target is the current weight, so nothing is asked.
          if (_goal == 'maintain_weight') ...[
            const SizedBox(height: 16),
            Text(
              'Your target is your current weight (${_weightController.text.trim()} ${_useImperialWeight ? 'lb' : 'kg'}).',
              key: const Key('maintain-target-note'),
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context)),
            ),
          ] else ...[
          const SizedBox(height: 24),
          Text(
            'TARGET WEIGHT (${_useImperialWeight ? 'LB' : 'KG'})',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondaryOf(context),
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 10),
          AppTextField(
            key: const Key('target-weight-field'),
            hint: _useImperialWeight ? 'e.g. 154' : 'e.g. 70',
            suffixText: _useImperialWeight ? 'lb' : 'kg',
            controller: _targetWeightController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            validator: _validateTargetWeight,
          ),
          ],
          const SizedBox(height: 20),
          AuthErrorBanner(message: _errorMessage),
          ElevatedButton(
            onPressed: _isLoading ? null : _onCompleteSetup,
            child: LoadingButtonChild(
              isLoading: _isLoading,
              child: const Text('Complete Setup'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact pill toggle for switching a field's input unit (cm/ft-in, kg/lb).
class _UnitToggle extends StatelessWidget {
  const _UnitToggle({
    required this.leftLabel,
    required this.rightLabel,
    required this.isRightSelected,
    required this.onChanged,
  });

  final String leftLabel;
  final String rightLabel;
  final bool isRightSelected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _segment(context, leftLabel, !isRightSelected, () => onChanged(false)),
          _segment(context, rightLabel, isRightSelected, () => onChanged(true)),
        ],
      ),
    );
  }

  Widget _segment(BuildContext context, String label, bool selected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppColors.accentOf(context) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : AppColors.textSecondaryOf(context),
          ),
        ),
      ),
    );
  }
}

/// Shown when the user comes back to a setup they left unfinished.
class _UnfinishedSetupNote extends StatelessWidget {
  const _UnfinishedSetupNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('unfinished-setup-note'),
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, color: AppColors.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              "Your profile isn't finished yet. Please complete these steps to start using NutriX. "
              'What you filled in before is saved.',
              style: TextStyle(fontSize: 13.5, height: 1.4, color: AppColors.textPrimaryOf(context)),
            ),
          ),
        ],
      ),
    );
  }
}
