import 'package:flutter/material.dart';

import '../data/exercise_data.dart';
import '../data/exercise_motion.dart';
import '../theme/app_colors.dart';
import '../widgets/exercise_animation.dart';
import '../widgets/workout_actions.dart';
import 'exercise_detail_screen.dart';

/// Every exercise, filtered by body part and goal — to look up how to do
/// one or to practise it. The plan itself is on the Exercise tab.
///
/// Approved "visual grid" design (2026-12-25): a soft green glow at the top,
/// body-part pills, a goal switch and a two-column grid of exercise pictures.
class ExerciseLibraryScreen extends StatefulWidget {
  const ExerciseLibraryScreen({super.key});

  @override
  State<ExerciseLibraryScreen> createState() => _ExerciseLibraryScreenState();
}

class _ExerciseLibraryScreenState extends State<ExerciseLibraryScreen> {
  String? _bodyPart; // null = all
  String? _goal; // null = all

  List<Exercise> get _matches => [
    for (final e in (_goal == null ? allExercises : exercisesForGoal(_goal!)))
      if (_bodyPart == null || e.bodyPart == _bodyPart) e,
  ];

  void _open(Exercise exercise) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ExerciseDetailScreen(
          exercise: exercise,
          queue: [exercise],
          level: exercise.level,
          beginRun: () => beginWorkout(context, title: exercise.name, level: exercise.level),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final matches = _matches;
    final goals = {
      for (final e in goalLabels.entries)
        if (e.key != 'all') e.key: e.value,
    };

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topCenter,
            radius: 1.1,
            colors: [dark ? const Color(0x2434C685) : const Color(0xFFE3F5EC), AppColors.scaffoldBg(context)],
            stops: const [0, 0.55],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _BackButton(onTap: () => Navigator.of(context).maybePop()),
                      const SizedBox(height: 16),
                      Text(
                        'Exercise Library',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${allExercises.length} exercises, all at home, no equipment',
                        style: TextStyle(fontSize: 13.5, color: AppColors.textSecondaryOf(context)),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SingleChildScrollView(
                  key: const Key('part-chips'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Row(
                    children: [
                      for (final entry in {'': 'All', ...bodyPartLabels}.entries) ...[
                        _Pill(
                          key: Key('part-${entry.key.isEmpty ? 'all' : entry.key}'),
                          label: entry.value,
                          selected: _bodyPart == (entry.key.isEmpty ? null : entry.key),
                          onTap: () => setState(() => _bodyPart = entry.key.isEmpty ? null : entry.key),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: _GoalSwitch(
                    options: {'': 'All', ...goals},
                    selected: _goal ?? '',
                    onSelect: (key) => setState(() => _goal = key.isEmpty ? null : key),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Text(
                    '${matches.length} exercise${matches.length == 1 ? '' : 's'}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ),
              ),
              if (matches.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(32, 0, 32, 80),
                      child: Text(
                        'No exercises match both filters.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textSecondaryOf(context)),
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.paddingOf(context).bottom),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) {
                      const gap = 14.0;
                      // Two columns on a phone; more on a wide window, so pictures stay about phone-sized.
                      final columns = ((constraints.crossAxisExtent + gap) / (200 + gap)).floor().clamp(2, 6);
                      final tile = (constraints.crossAxisExtent - gap * (columns - 1)) / columns;
                      return SliverGrid(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          crossAxisSpacing: gap,
                          mainAxisSpacing: 16,
                          // Picture, then two lines for the name, then the details.
                          mainAxisExtent: tile + 76,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (context, i) => _ExerciseTile(exercise: matches[i], onTap: () => _open(matches[i])),
                          childCount: matches.length,
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: 'Back',
      child: Material(
        color: dark ? Colors.white.withValues(alpha: 0.08) : Colors.white.withValues(alpha: 0.8),
        shape: const CircleBorder(),
        elevation: dark ? 0 : 1,
        shadowColor: const Color(0x33102A1E),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(Icons.arrow_back_rounded, size: 20, color: AppColors.textPrimaryOf(context)),
          ),
        ),
      ),
    );
  }
}

/// A body-part filter: green when chosen.
class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final on = dark ? AppColors.primaryOnDark : AppColors.primary;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? on : (dark ? const Color(0xFF1E2226) : Colors.white),
        shape: StadiumBorder(
          side: BorderSide(color: selected ? on : (dark ? const Color(0xFF2A2F35) : const Color(0xFFE3E8E6))),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: selected
                    ? (dark ? const Color(0xFF0B1210) : Colors.white)
                    : (dark ? const Color(0xFFC9CED4) : const Color(0xFF3B4240)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The goal filter: one rounded strip, the chosen goal raised in white.
class _GoalSwitch extends StatelessWidget {
  const _GoalSwitch({required this.options, required this.selected, required this.onSelect});

  final Map<String, String> options; // '' = All
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1E2226) : const Color(0xFFF0F3F2),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final entry in options.entries)
            Expanded(
              child: Semantics(
                button: true,
                selected: entry.key == selected,
                child: GestureDetector(
                  key: Key('goal-${entry.key.isEmpty ? 'all' : entry.key}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelect(entry.key),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOut,
                    height: 34,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: entry.key == selected
                          ? (dark ? AppColors.darkCardElevated : Colors.white)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: entry.key == selected && !dark
                          ? const [BoxShadow(color: Color(0x1A102A1E), blurRadius: 3, offset: Offset(0, 1))]
                          : null,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        entry.value,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: entry.key == selected
                              ? AppColors.textPrimaryOf(context)
                              : AppColors.textSecondaryOf(context),
                        ),
                      ),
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

/// One exercise in the grid: its picture, name, amount and level.
class _ExerciseTile extends StatelessWidget {
  const _ExerciseTile({required this.exercise, required this.onTap});

  final Exercise exercise;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final slug = motionSlug(exercise.name);
    final level = levelLabels[exercise.level] ?? exercise.level;
    return Semantics(
      button: true,
      label: '${exercise.name}, ${exercise.duration}, $level',
      excludeSemantics: true,
      child: InkWell(
        key: Key('library-${exercise.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: ColoredBox(
                  color: const Color(0xFFEEF0F4), // the animations' own background
                  child: slug == null
                      ? Icon(bodyPartIcons[exercise.bodyPart], color: AppColors.primary, size: 40)
                      : LayoutBuilder(
                          builder: (context, c) => Image.asset(
                            motionPosterAsset(slug, motionFigureOf(context)),
                            fit: BoxFit.cover,
                            cacheWidth: (c.maxWidth * MediaQuery.devicePixelRatioOf(context)).round(),
                            excludeFromSemantics: true,
                            errorBuilder: (_, _, _) =>
                                Icon(bodyPartIcons[exercise.bodyPart], color: AppColors.primary, size: 40),
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              exercise.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                height: 1.3,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimaryOf(context),
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  Text(
                    exercise.duration,
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondaryOf(context)),
                  ),
                  const SizedBox(width: 6),
                  _LevelBadge(level: exercise.level, label: level),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LevelBadge extends StatelessWidget {
  const _LevelBadge({required this.level, required this.label});

  final String level;
  final String label;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (Color fg, Color bg) = switch (level) {
      'beginner' =>
        dark
            ? (const Color(0xFF7CE3B4), const Color(0x2434C685))
            : (const Color(0xFF0B6E4F), const Color(0xFFE7F5EE)),
      'intermediate' =>
        dark
            ? (const Color(0xFFF7C873), const Color(0x24F2A93B))
            : (const Color(0xFF9A5B00), const Color(0xFFFCEFD9)),
      _ =>
        dark
            ? (const Color(0xFFFDA29B), const Color(0x29F04438))
            : (const Color(0xFFB42318), const Color(0xFFFDE7E4)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}
