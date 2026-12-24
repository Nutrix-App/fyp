import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Brand pieces shared by the splash and onboarding screens (the approved
/// "NutriX splash and onboarding redesign"): the leaf mark, a dashed scan
/// ring, and the saffron accent.
const Color kSaffron = Color(0xFFF2A93B);
const Color kBrandGreen = Color(0xFF12805C);

/// Whether looping motion should run. Off when the phone asks for reduced
/// motion: everything then sits in its finished place.
bool motionAllowed(BuildContext context) => !MediaQuery.disableAnimationsOf(context);

/// The NutriX logo used on every screen (approved Option B, 2026-12-25):
/// the leaf, then "Nutri" in the brand green and a saffron "X", Roboto 900.
/// Only the size changes from screen to screen.
class NutrixWordmark extends StatelessWidget {
  const NutrixWordmark({super.key, this.size = 24, this.leaf = true});

  /// Font size of the word; the leaf is drawn a little larger.
  final double size;
  final bool leaf;

  @override
  Widget build(BuildContext context) {
    final word = Text.rich(
      TextSpan(
        text: 'Nutri',
        style: TextStyle(color: AppColors.accentOf(context)),
        children: const [TextSpan(text: 'X', style: TextStyle(color: kSaffron))],
      ),
      maxLines: 1,
      style: wordmarkStyle(size),
    );
    if (!leaf) return word;
    return Row(
      key: const Key('nutrix-wordmark'),
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(child: LeafMark(size: size * 1.25)),
        SizedBox(width: size * 0.25),
        Flexible(child: word),
      ],
    );
  }
}

/// The wordmark's text style: Roboto 900, a little tighter when large.
TextStyle wordmarkStyle(double size) => TextStyle(
  fontSize: size,
  fontWeight: FontWeight.w900,
  letterSpacing: size >= 40 ? -1 : -0.5,
  height: 1.1,
);

/// The NutriX leaf mark: a green leaf with a white vein and a saffron dot.
class LeafMark extends StatelessWidget {
  const LeafMark({super.key, this.size = 78});

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'NutriX',
    image: true,
    child: CustomPaint(size: Size.square(size), painter: _LeafPainter()),
  );
}

class _LeafPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 64; // drawn on a 64 x 64 grid
    final leaf = Path()
      ..moveTo(14 * s, 50 * s)
      ..cubicTo(14 * s, 26 * s, 28 * s, 12 * s, 52 * s, 12 * s)
      ..cubicTo(52 * s, 36 * s, 38 * s, 50 * s, 14 * s, 50 * s)
      ..close();
    canvas.drawPath(leaf, Paint()..color = kBrandGreen);
    final vein = Path()
      ..moveTo(14 * s, 50 * s)
      ..cubicTo(24 * s, 40 * s, 33 * s, 31 * s, 44 * s, 21 * s);
    canvas.drawPath(
      vein,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2 * s
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(47 * s, 47 * s), 7 * s, Paint()..color = kSaffron);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// A circle drawn as dashes (the scan ring). [pattern] alternates dash and
/// gap lengths along the circle.
class DashedRing extends StatelessWidget {
  const DashedRing({
    super.key,
    required this.diameter,
    required this.color,
    this.strokeWidth = 3,
    this.pattern = const [70, 40, 14, 40],
  });

  final double diameter;
  final Color color;
  final double strokeWidth;
  final List<double> pattern;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(diameter),
    painter: _DashedRingPainter(color, strokeWidth, pattern),
  );
}

class _DashedRingPainter extends CustomPainter {
  _DashedRingPainter(this.color, this.strokeWidth, this.pattern);

  final Color color;
  final double strokeWidth;
  final List<double> pattern;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.width / 2 - strokeWidth;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: radius);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    final circumference = 2 * math.pi * radius;
    var travelled = 0.0;
    var i = 0;
    while (travelled < circumference) {
      final length = pattern[i % pattern.length];
      if (i.isEven) {
        final start = travelled / radius;
        final sweep = math.min(length, circumference - travelled) / radius;
        canvas.drawArc(rect, start, sweep, false, paint);
      }
      travelled += length;
      i++;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRingPainter old) =>
      old.color != color || old.strokeWidth != strokeWidth;
}
