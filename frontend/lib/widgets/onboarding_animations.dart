import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'brand_motion.dart';

/// The three onboarding pictures of the approved redesign, each drawn on a
/// 342 x 392 card and scaled to fit the screen. Each one moves:
/// 1. scan, in a loop: the corners zoom, a scan line runs over the plate,
///    then the result card comes up and goes;
/// 2. NutriBot: the chat plays out one message at a time;
/// 3. goals: the calorie ring and the carbs / protein / fats bars fill up
///    while their numbers count.
/// Looping motion stops after a while; with reduced motion everything shows
/// in its finished place.
const Size kOnboardingCard = Size(342, 392);

/// The card the pictures sit on.
class OnboardingCard extends StatelessWidget {
  const OnboardingCard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AspectRatio(
      aspectRatio: kOnboardingCard.width / kOnboardingCard.height,
      child: Container(
        decoration: BoxDecoration(
          color: dark ? AppColors.accentOf(context).withValues(alpha: 0.12) : const Color(0xFFE4F1EA),
          borderRadius: BorderRadius.circular(32),
        ),
        clipBehavior: Clip.antiAlias,
        child: FittedBox(
          child: SizedBox(width: kOnboardingCard.width, height: kOnboardingCard.height, child: child),
        ),
      ),
    );
  }
}

void _startOnce(BuildContext context, AnimationController controller) {
  if (motionAllowed(context)) {
    controller.forward();
  } else {
    controller.value = 1;
  }
}

double _ease(double t, double from, double to, [Curve curve = Curves.easeOut]) =>
    curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

// --------------------------------------------------------------- 1. scan ---

class ScanAnimation extends StatefulWidget {
  const ScanAnimation({super.key});

  @override
  State<ScanAnimation> createState() => _ScanAnimationState();
}

class _ScanAnimationState extends State<ScanAnimation> with SingleTickerProviderStateMixin {
  /// One full scan: the line runs down the plate, the result card comes up,
  /// stays a moment and goes, then the next scan starts.
  static const _cycle = Duration(seconds: 10); // slow, as the user asked

  /// About 3 minutes of scanning, then it rests on the result (a loop that
  /// never ends would keep the phone busy).
  static const _cycles = 18;

  /// Where a still picture shows the result card (end of the loop, or
  /// reduced motion).
  static const _restAt = 0.75;

  late final AnimationController _scan = AnimationController(vsync: this, duration: _cycle)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _scan.value = _restAt;
    });
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (motionAllowed(context)) {
      _scan.repeat(count: _cycles);
    } else {
      _scan.value = _restAt;
    }
  }

  @override
  void dispose() {
    _scan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final green = AppColors.accentOf(context);
    return AnimatedBuilder(
      animation: _scan,
      builder: (context, _) {
        final t = _scan.value;
        // Corners: one gentle, slow zoom in and back out per scan (1.0 -> 0.96 -> 1.0).
        final zoom = 1 - 0.04 * (0.5 - 0.5 * math.cos(t * 2 * math.pi));
        // The scan line goes down the plate (first 45%), fading in and out at the ends.
        final line = (t / 0.45).clamp(0.0, 1.0);
        final scanY = line * 176;
        final scanOpacity = t > 0.45 ? 0.0 : (line < 0.12 ? line / 0.12 : (line > 0.88 ? (1 - line) / 0.12 : 1.0));
        // Then the result card comes up, stays, and goes before the next scan.
        final card = t < 0.9 ? _ease(t, 0.48, 0.58) : 1 - _ease(t, 0.9, 1.0);
        return Stack(
          children: [
            // A still circle behind the plate (no turning, no dashed ring).
            Positioned(
              left: 171 - 126,
              top: 168 - 126,
              child: Container(
                width: 252,
                height: 252,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: green.withValues(alpha: 0.18)),
                ),
              ),
            ),
            Positioned(
              left: 63,
              top: 50,
              child: Transform.scale(
                scale: zoom,
                child: _Corners(color: green),
              ),
            ),
            Positioned(
              left: 81,
              top: 78,
              // The plate stays still.
              child: const CustomPaint(size: Size(180, 180), painter: _BiryaniPainter()),
            ),
            Positioned(
              left: 75,
              top: 76 + scanY,
              child: Opacity(
                opacity: scanOpacity.clamp(0.0, 1.0),
                child: Container(
                  width: 192,
                  height: 3,
                  decoration: BoxDecoration(
                    color: const Color(0xFF22A06B),
                    borderRadius: BorderRadius.circular(2),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF22A06B).withValues(alpha: 0.55),
                        blurRadius: 14,
                        spreadRadius: 3,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 20,
              child: Opacity(
                opacity: card,
                child: Transform.translate(offset: Offset(0, 20 * (1 - card)), child: const _ScanResultCard()),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Corners extends StatelessWidget {
  const _Corners({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    BorderSide side() => BorderSide(color: color, width: 4);
    Widget corner({bool top = false, bool left = false}) => Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        border: Border(
          top: top ? side() : BorderSide.none,
          bottom: top ? BorderSide.none : side(),
          left: left ? side() : BorderSide.none,
          right: left ? BorderSide.none : side(),
        ),
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(top && left ? 12 : 0),
          topRight: Radius.circular(top && !left ? 12 : 0),
          bottomLeft: Radius.circular(!top && left ? 12 : 0),
          bottomRight: Radius.circular(!top && !left ? 12 : 0),
        ),
      ),
    );
    return SizedBox(
      width: 216,
      height: 236,
      child: Stack(
        children: [
          Positioned(left: 0, top: 0, child: corner(top: true, left: true)),
          Positioned(right: 0, top: 0, child: corner(top: true)),
          Positioned(left: 0, bottom: 0, child: corner(left: true)),
          Positioned(right: 0, bottom: 0, child: corner()),
        ],
      ),
    );
  }
}

/// A plate of biryani: rice, two pieces of chicken, a few herbs.
class _BiryaniPainter extends CustomPainter {
  const _BiryaniPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(const Offset(90, 94), 84, Paint()..color = const Color(0xFFC9DCD1));
    canvas.drawCircle(const Offset(90, 88), 84, Paint()..color = Colors.white);
    canvas.drawCircle(const Offset(90, 88), 62, Paint()..color = const Color(0xFFF3C460));
    final rice = Paint()..color = const Color(0xFFFFF3D1);
    const grains = [
      [62.0, 70.0, -25.0],
      [80.0, 58.0, 20.0],
      [104.0, 62.0, -10.0],
      [120.0, 80.0, 35.0],
      [66.0, 98.0, 10.0],
      [88.0, 112.0, -30.0],
      [112.0, 108.0, 15.0],
      [94.0, 82.0, -40.0],
      [74.0, 80.0, 50.0],
      [128.0, 98.0, -15.0],
    ];
    for (final g in grains) {
      canvas.save();
      canvas.translate(g[0], g[1]);
      canvas.rotate(g[2] * math.pi / 180);
      canvas.drawOval(const Rect.fromLTWH(-5, -2.4, 10, 4.8), rice);
      canvas.restore();
    }
    final chicken = Path()
      ..moveTo(84, 84)
      ..quadraticBezierTo(98, 66, 114, 82)
      ..quadraticBezierTo(108, 100, 90, 96)
      ..close();
    canvas.drawPath(chicken, Paint()..color = const Color(0xFFB9622C));
    final chicken2 = Path()
      ..moveTo(54, 104)
      ..quadraticBezierTo(64, 90, 78, 100)
      ..quadraticBezierTo(74, 114, 60, 112)
      ..close();
    canvas.drawPath(chicken2, Paint()..color = const Color(0xFFA8562A));
    canvas.drawCircle(const Offset(108, 122), 5, Paint()..color = const Color(0xFF2F8F5B));
    canvas.drawCircle(const Offset(60, 76), 4, Paint()..color = const Color(0xFF2F8F5B));
    canvas.drawCircle(const Offset(118, 64), 3.5, Paint()..color = const Color(0xFFE85D3B));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ScanResultCard extends StatelessWidget {
  const _ScanResultCard();

  @override
  Widget build(BuildContext context) {
    final green = AppColors.accentOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.cardOf(context),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 28, offset: const Offset(0, 10)),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: green.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14)),
            child: Icon(Icons.rice_bowl_outlined, color: green),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Biryani',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimaryOf(context)),
                ),
                const SizedBox(height: 3),
                Text(
                  '½ plate · 196 g',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: AppColors.textSecondaryOf(context)),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '323',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: green),
              ),
              Text(
                'kcal',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondaryOf(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ 2. NutriBot ---

class ChatAnimation extends StatefulWidget {
  const ChatAnimation({super.key});

  @override
  State<ChatAnimation> createState() => _ChatAnimationState();
}

class _ChatAnimationState extends State<ChatAnimation> with SingleTickerProviderStateMixin {
  // One run: the header, your message, NutriBot typing, its question, the
  // buttons, then the note.
  late final AnimationController _play = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _startOnce(context, _play);
  }

  @override
  void dispose() {
    _play.dispose();
    super.dispose();
  }

  Widget _appear(double t, double at, Widget child, {bool fromRight = false}) {
    final p = _ease(t, at, at + 0.1);
    return Opacity(
      opacity: p,
      child: Transform.translate(offset: Offset((fromRight ? 16 : -16) * (1 - p), 10 * (1 - p)), child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final green = AppColors.accentOf(context);
    final text = AppColors.textPrimaryOf(context);
    final soft = AppColors.textSecondaryOf(context);
    return AnimatedBuilder(
      animation: _play,
      builder: (context, _) {
        final t = _play.value;
        final typing = t > 0.3 && t < 0.48;
        return SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _appear(
                t,
                0.0,
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: kBrandGreen, borderRadius: BorderRadius.circular(20)),
                      child: const Icon(Icons.forum_outlined, color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'NutriBot',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: text),
                        ),
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(color: Color(0xFF22A06B), shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 5),
                            Text('Online', style: TextStyle(fontSize: 12, color: green)),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: _appear(
                  t,
                  0.12,
                  Container(
                    constraints: const BoxConstraints(maxWidth: 250),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    decoration: const BoxDecoration(
                      color: kBrandGreen,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(18),
                        topRight: Radius.circular(18),
                        bottomLeft: Radius.circular(18),
                        bottomRight: Radius.circular(6),
                      ),
                    ),
                    child: const Text(
                      'Lunch mein 2 roti aur 1 katori daal mash add karo',
                      style: TextStyle(fontSize: 14, height: 1.45, color: Colors.white),
                    ),
                  ),
                  fromRight: true,
                ),
              ),
              const SizedBox(height: 12),
              if (typing)
                _TypingDots(t: t)
              else
                _appear(
                  t,
                  0.48,
                  Container(
                    constraints: const BoxConstraints(maxWidth: 270),
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    decoration: BoxDecoration(
                      color: AppColors.cardOf(context),
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(18),
                        topRight: Radius.circular(18),
                        bottomRight: Radius.circular(18),
                        bottomLeft: Radius.circular(6),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Lunch mein yeh add kar doon?', style: TextStyle(fontSize: 14, height: 1.45, color: text)),
                        const SizedBox(height: 8),
                        for (final item in const ['2 roti', '1 katori daal mash'])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Row(
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(color: kSaffron, shape: BoxShape.circle),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(item, style: TextStyle(fontSize: 13.5, color: soft)),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 6),
                        Opacity(
                          opacity: _ease(t, 0.62, 0.72),
                          child: Row(
                            children: [
                              Expanded(
                                child: Container(
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: kBrandGreen,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  padding: const EdgeInsets.symmetric(horizontal: 8),
                                  child: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      'Haan, add karo',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                width: 64,
                                height: 36,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AppColors.borderOf(context)),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    'Nahi',
                                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: text),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              _appear(
                t,
                0.8,
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: AppColors.cardOf(context), borderRadius: BorderRadius.circular(999)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check_rounded, size: 16, color: Color(0xFF22A06B)),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Saved only after you confirm',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: green),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TypingDots extends StatelessWidget {
  const _TypingDots({required this.t});
  final double t;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(color: AppColors.cardOf(context), borderRadius: BorderRadius.circular(18)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Opacity(
                opacity: 0.35 + 0.65 * (0.5 + 0.5 * math.sin((t * 40 - i) * math.pi / 2)),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: AppColors.textMutedOf(context), shape: BoxShape.circle),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------- 3. goals ---

class GoalsAnimation extends StatefulWidget {
  const GoalsAnimation({super.key});

  @override
  State<GoalsAnimation> createState() => _GoalsAnimationState();
}

class _GoalsAnimationState extends State<GoalsAnimation> with SingleTickerProviderStateMixin {
  late final AnimationController _fill = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _startOnce(context, _fill);
  }

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final green = AppColors.accentOf(context);
    final text = AppColors.textPrimaryOf(context);
    final soft = AppColors.textSecondaryOf(context);
    return AnimatedBuilder(
      animation: _fill,
      builder: (context, _) {
        final t = _fill.value;
        final ring = _ease(t, 0.0, 0.6, Curves.easeOutCubic);
        final carbs = _ease(t, 0.15, 0.65, Curves.easeOutCubic);
        final protein = _ease(t, 0.25, 0.75, Curves.easeOutCubic);
        final fats = _ease(t, 0.35, 0.85, Curves.easeOutCubic);
        final rest = _ease(t, 0.6, 0.95);
        String grams(double p, int g) => '${(g * p).round()} g';
        Widget bar(String label, double p, int g, double width, Color color) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: soft),
                  ),
                ),
                Text(
                  grams(p, g),
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: text),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Container(
              height: 6,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(3)),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: width * p,
                child: Container(
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
                ),
              ),
            ),
          ],
        );
        return SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.cardOf(context),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 22, offset: const Offset(0, 8)),
                  ],
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: 112,
                          height: 112,
                          child: CustomPaint(
                            painter: _RingPainter(progress: 0.66 * ring, color: green),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _withComma((1850 * ring).round()),
                                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: text),
                                  ),
                                  Text(
                                    'kcal / day',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: soft),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            children: [
                              bar('Carbs', carbs, 231, 0.62, AppColors.info),
                              const SizedBox(height: 10),
                              bar('Protein', protein, 93, 0.48, green),
                              const SizedBox(height: 10),
                              bar('Fats', fats, 62, 0.40, kSaffron),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Positioned(
                      left: -6,
                      top: -8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.borderOf(context).withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'SAMPLE',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                            color: soft,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Opacity(
                opacity: rest,
                child: Transform.translate(
                  offset: Offset(0, 14 * (1 - rest)),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _GoalTile(
                              icon: Icons.tune_rounded,
                              tint: kSaffron,
                              text: 'From your age, height, weight and goal',
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _GoalTile(
                              icon: Icons.fitness_center_rounded,
                              tint: green,
                              text: '30-day home workout plan',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(color: kBrandGreen, borderRadius: BorderRadius.circular(20)),
                        child: Row(
                          children: [
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "TODAY'S WORKOUT",
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFFBFE6D3),
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Day 1 · Legs & Glutes',
                                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.16),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.play_arrow_rounded, color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

String _withComma(int n) => n >= 1000 ? '${n ~/ 1000},${(n % 1000).toString().padLeft(3, '0')}' : '$n';

class _GoalTile extends StatelessWidget {
  const _GoalTile({required this.icon, required this.tint, required this.text});
  final IconData icon;
  final Color tint;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 118),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.cardOf(context), borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: tint.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, size: 20, color: tint),
          ),
          const SizedBox(height: 8),
          Text(
            text,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.3,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimaryOf(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.color});
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: size.width / 2 - stroke / 2 - 4);
    canvas.drawArc(
      rect,
      0,
      2 * math.pi,
      false,
      Paint()
        ..color = color.withValues(alpha: 0.15)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (progress <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.progress != progress || old.color != color;
}
