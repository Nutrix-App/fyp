import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_text_field.dart';
import '../widgets/selection_card.dart';
import '../widgets/setup_progress_header.dart';
import 'home_screen.dart';

/// User Setup flow: Identity -> Stats -> Goal (design/Setup_ Identity.png,
/// Setup_ Stats.png, Setup_ Goal.png). The 4th Figma step (Health Profile /
/// medical conditions) is intentionally excluded — CLAUDE.md scopes that
/// out for now ("koi medical condition/alert logic nahi abhi"), so the
/// progress header here reflects the real 3-step flow instead of Figma's
/// "Step X of 4".
///
/// Backend wiring (PUT /api/users/setup) comes in Phase 4. For now,
/// "Complete Setup" just surfaces the collected values so they can be
/// eyeballed for correctness.
class UserSetupScreen extends StatefulWidget {
  const UserSetupScreen({super.key});

  @override
  State<UserSetupScreen> createState() => _UserSetupScreenState();
}

const _totalSteps = 3;

class _UserSetupScreenState extends State<UserSetupScreen> {
  int _step = 1;

  final _identityFormKey = GlobalKey<FormState>();
  final _statsFormKey = GlobalKey<FormState>();

  final _ageController = TextEditingController();
  final _heightController = TextEditingController();
  final _weightController = TextEditingController();

  String? _gender;
  String? _goal;
  bool _showGenderError = false;
  bool _showGoalError = false;

  @override
  void dispose() {
    _ageController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  String? _validateAge(String? value) {
    if (value == null || value.trim().isEmpty) return 'Age is required';
    final age = int.tryParse(value.trim());
    if (age == null) return 'Enter a valid number';
    if (age < 1 || age > 120) return 'Enter an age between 1 and 120';
    return null;
  }

  String? _validateHeight(String? value) {
    if (value == null || value.trim().isEmpty) return 'Height is required';
    final height = double.tryParse(value.trim());
    if (height == null) return 'Enter a valid number';
    if (height < 1) return 'Enter a valid height';
    return null;
  }

  String? _validateWeight(String? value) {
    if (value == null || value.trim().isEmpty) return 'Weight is required';
    final weight = double.tryParse(value.trim());
    if (weight == null) return 'Enter a valid number';
    if (weight < 1) return 'Enter a valid weight';
    return null;
  }

  void _onIdentityNext() {
    final formValid = _identityFormKey.currentState!.validate();
    setState(() => _showGenderError = _gender == null);
    if (!formValid || _gender == null) return;

    setState(() => _step = 2);
  }

  void _onStatsNext() {
    if (!_statsFormKey.currentState!.validate()) return;
    setState(() => _step = 3);
  }

  void _onCompleteSetup() {
    setState(() => _showGoalError = _goal == null);
    if (_goal == null) return;

    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Setup Complete (Demo)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Backend integration comes in Phase 4. Collected values:',
              style: AppTextStyles.body,
            ),
            const SizedBox(height: 12),
            Text('Gender: $_gender'),
            Text('Age: ${_ageController.text}'),
            Text('Height: ${_heightController.text} cm'),
            Text('Weight: ${_weightController.text} kg'),
            Text('Goal: $_goal'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              Navigator.of(context).pushAndRemoveUntil(
                PageRouteBuilder(
                  transitionDuration: const Duration(milliseconds: 350),
                  pageBuilder: (_, animation, __) => const HomeScreen(),
                  transitionsBuilder: (_, animation, __, child) =>
                      FadeTransition(opacity: animation, child: child),
                ),
                (route) => false,
              );
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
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
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: [
              SetupProgressHeader(step: _step, totalSteps: _totalSteps, onBack: _onBack),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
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
                    child: switch (_step) {
                      1 => _buildIdentityStep(),
                      2 => _buildStatsStep(),
                      _ => _buildGoalStep(),
                    },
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
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(
        key: const ValueKey('identity-step'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Tell us about yourself', style: AppTextStyles.heading),
          const SizedBox(height: 8),
          const Text(
            'This helps us personalize your health journey.',
            style: AppTextStyles.body,
          ),
          const SizedBox(height: 24),
          const Text(
            'GENDER',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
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
            label: 'AGE',
            hint: 'e.g. 25',
            controller: _ageController,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            validator: _validateAge,
          ),
          const SizedBox(height: 28),
          ElevatedButton(
            onPressed: _onIdentityNext,
            child: Row(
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
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(
        key: const ValueKey('stats-step'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('What are your current stats?', style: AppTextStyles.heading),
          const SizedBox(height: 8),
          const Text(
            'We use this to calculate your personalized daily calorie and nutrient targets.',
            style: AppTextStyles.body,
          ),
          const SizedBox(height: 24),
          AppTextField(
            label: 'Height (cm)',
            hint: 'e.g. 175',
            controller: _heightController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.next,
            validator: _validateHeight,
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'Weight (kg)',
            hint: 'e.g. 70',
            controller: _weightController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            validator: _validateWeight,
          ),
          const SizedBox(height: 28),
          ElevatedButton(
            onPressed: _onStatsNext,
            child: Row(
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
    return Column(
      key: const ValueKey('goal-step'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('What is your primary goal?', style: AppTextStyles.heading),
        const SizedBox(height: 8),
        const Text(
          "We'll use this to tailor your daily nutritional targets and meal recommendations.",
          style: AppTextStyles.body,
        ),
        const SizedBox(height: 24),
        SelectionCard(
          icon: Icons.trending_down_rounded,
          title: 'Lose Weight',
          subtitle: 'Burn fat and improve metabolic health',
          selected: _goal == 'lose_weight',
          onTap: () => setState(() {
            _goal = 'lose_weight';
            _showGoalError = false;
          }),
        ),
        const SizedBox(height: 12),
        SelectionCard(
          icon: Icons.balance_rounded,
          title: 'Maintain Weight',
          subtitle: 'Optimize energy levels and stay fit',
          selected: _goal == 'maintain_weight',
          onTap: () => setState(() {
            _goal = 'maintain_weight';
            _showGoalError = false;
          }),
        ),
        const SizedBox(height: 12),
        SelectionCard(
          icon: Icons.fitness_center_rounded,
          title: 'Gain Weight',
          subtitle: 'Build muscle mass and strength',
          selected: _goal == 'gain_weight',
          onTap: () => setState(() {
            _goal = 'gain_weight';
            _showGoalError = false;
          }),
        ),
        if (_showGoalError) ...[
          const SizedBox(height: 8),
          const Text(
            'Please select a goal',
            style: TextStyle(color: AppColors.error, fontSize: 12.5),
          ),
        ],
        const SizedBox(height: 28),
        ElevatedButton(
          onPressed: _onCompleteSetup,
          child: const Text('Complete Setup'),
        ),
      ],
    );
  }
}
