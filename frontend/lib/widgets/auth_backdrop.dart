import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'brand_motion.dart';

/// The approved Login/Signup background (the "NutriX Login & Signup Redesign"
/// canvas), the same on both screens: a soft gradient, a slowly drifting
/// green glow at the top right and a saffron glow at the bottom left, a
/// NutriBot chat bubble with typing dots at the top left, and the big outline
/// leaf at the bottom right that sways. [child] is drawn on top.
///
/// The motion runs a few minutes and then rests (and not at all when the
/// phone asks for reduced motion), so the screen isn't kept busy forever.
class AuthBackdrop extends StatefulWidget {
  const AuthBackdrop({super.key, required this.child});

  final Widget child;

  /// One motion cycle. Everything loops a whole number of times inside it.
  static const cycle = Duration(seconds: 12);

  /// How many cycles run before the motion rests.
  static const cycles = 15;

  @override
  State<AuthBackdrop> createState() => _AuthBackdropState();
}

class _AuthBackdropState extends State<AuthBackdrop> with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(vsync: this, duration: AuthBackdrop.cycle);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (motionAllowed(context)) _motion.repeat(count: AuthBackdrop.cycles);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = _BackdropColors(dark);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors.top, colors.bottom],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: _motion,
                    builder: (context, _) =>
                        CustomPaint(painter: _BackdropPainter(t: _motion.value, colors: colors)),
                  ),
                ),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

class _BackdropColors {
  _BackdropColors(bool dark)
    : top = dark ? const Color(0xFF121519) : const Color(0xFFF2F7F4),
      bottom = dark ? const Color(0xFF171A1E) : const Color(0xFFFAFAF7),
      glowGreen = dark ? const Color(0x1A34C685) : const Color(0x1A12805C),
      glowSaffron = dark ? const Color(0x0FF2A93B) : const Color(0x1AF2A93B),
      bubbleTop = dark ? const Color(0x38F2A93B) : const Color(0x4DF2A93B),
      bubbleBottom = dark ? const Color(0x08F2A93B) : const Color(0x0AF2A93B),
      dots = dark ? const Color(0xE6F2A93B) : Colors.white,
      leafLine = dark ? const Color(0x3334C685) : const Color(0x3812805C);

  final Color top;
  final Color bottom;
  final Color glowGreen;
  final Color glowSaffron;
  final Color bubbleTop;
  final Color bubbleBottom;
  final Color dots;
  final Color leafLine;
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter({required this.t, required this.colors});

  /// Position in the motion cycle, 0..1.
  final double t;
  final _BackdropColors colors;

  /// The design was drawn on a 390 px wide phone; pieces keep their place
  /// relative to the screen corners.
  static const _designWidth = 390.0;

  /// 0..1..0 once per [times] loops of the cycle.
  double _wave(int times) => 0.5 - 0.5 * math.cos(2 * math.pi * t * times);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Green glow, top right, drifting slowly.
    final drift = _wave(1);
    _glow(canvas, Offset(w - 20 - 14 * drift, 30 + 10 * drift), 200, colors.glowGreen);
    // Saffron glow, bottom left.
    _glow(canvas, Offset(20, h - 54), 210, colors.glowSaffron);

    _chatBubble(canvas);
    _leaf(canvas, Offset(w - _designWidth + 214, h - 244));
  }

  void _glow(Canvas canvas, Offset center, double radius, Color color) {
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)], stops: const [0, 0.68]).createShader(rect),
    );
  }

  /// NutriBot: a soft saffron chat bubble that bobs, with three typing dots.
  void _chatBubble(Canvas canvas) {
    final origin = Offset(18, 26 - 5 * _wave(2));
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    final bubble = Path()
      ..moveTo(16, 4)
      ..lineTo(56, 4)
      ..arcToPoint(const Offset(68, 16), radius: const Radius.circular(12))
      ..lineTo(68, 32)
      ..arcToPoint(const Offset(56, 44), radius: const Radius.circular(12))
      ..lineTo(28, 44)
      ..lineTo(16, 54)
      ..lineTo(16, 44)
      ..arcToPoint(const Offset(4, 32), radius: const Radius.circular(12))
      ..lineTo(4, 16)
      ..arcToPoint(const Offset(16, 4), radius: const Radius.circular(12))
      ..close();
    canvas.drawPath(
      bubble,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.bubbleTop, colors.bubbleBottom],
        ).createShader(const Rect.fromLTWH(0, 0, 70, 58)),
    );
    // Typing dots: each hops up and back, one after the other (8 per cycle).
    for (var i = 0; i < 3; i++) {
      final phase = (t * 8 - i * 0.14) % 1;
      final hop = phase < 0.6 ? math.sin(math.pi * phase / 0.6) : 0.0;
      final dot = Paint()..color = colors.dots.withValues(alpha: colors.dots.a * (0.5 + 0.5 * hop));
      canvas.drawCircle(Offset(23 + i * 12.0, 24 - 4 * hop), 3, dot);
    }
    canvas.restore();
  }

  /// The big outline leaf at the bottom right, swaying around its stem.
  void _leaf(Canvas canvas, Offset topLeft) {
    const size = 300.0;
    const s = size / 64;
    final pivot = topLeft + const Offset(size * 0.22, size * 0.78);
    final angle = (-12 + 4 * _wave(1)) * math.pi / 180;
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(angle);
    canvas.translate(-size * 0.22, -size * 0.78);
    final paint = Paint()
      ..color = colors.leafLine
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5 * s;
    final leaf = Path()
      ..moveTo(14 * s, 50 * s)
      ..cubicTo(14 * s, 26 * s, 28 * s, 12 * s, 52 * s, 12 * s)
      ..cubicTo(52 * s, 36 * s, 38 * s, 50 * s, 14 * s, 50 * s)
      ..close();
    final vein = Path()
      ..moveTo(14 * s, 50 * s)
      ..cubicTo(24 * s, 40 * s, 33 * s, 31 * s, 44 * s, 21 * s);
    canvas.drawPath(leaf, paint);
    canvas.drawPath(vein, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BackdropPainter old) => old.t != t || old.colors.top != colors.top;
}

/// The NutriX logo above the auth card: the green leaf and "NutriX" with a
/// saffron X, centred.
class AuthLogo extends StatelessWidget {
  const AuthLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      key: const Key('auth-logo'),
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(size: const Size.square(44), painter: _LogoLeafPainter(AppColors.accentOf(context), AppColors.scaffoldBg(context))),
        const SizedBox(width: 8),
        Text.rich(
          TextSpan(
            text: 'Nutri',
            children: const [TextSpan(text: 'X', style: TextStyle(color: kSaffron))],
          ),
          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 0.2, color: AppColors.textPrimaryOf(context)),
        ),
      ],
    );
  }
}

class _LogoLeafPainter extends CustomPainter {
  _LogoLeafPainter(this.leaf, this.vein);

  final Color leaf;
  final Color vein;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 64;
    canvas.drawPath(
      Path()
        ..moveTo(14 * s, 50 * s)
        ..cubicTo(14 * s, 26 * s, 28 * s, 12 * s, 52 * s, 12 * s)
        ..cubicTo(52 * s, 36 * s, 38 * s, 50 * s, 14 * s, 50 * s)
        ..close(),
      Paint()..color = leaf,
    );
    canvas.drawPath(
      Path()
        ..moveTo(14 * s, 50 * s)
        ..cubicTo(24 * s, 40 * s, 33 * s, 31 * s, 44 * s, 21 * s),
      Paint()
        ..color = vein
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5 * s
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _LogoLeafPainter old) => old.leaf != leaf || old.vein != vein;
}

/// The raised card that holds the Login/Signup form.
class AuthCard extends StatelessWidget {
  const AuthCard({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(22, 26, 22, 22)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      key: const Key('auth-card'),
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.cardOf(context),
        borderRadius: BorderRadius.circular(26),
        boxShadow: dark
            ? const [BoxShadow(color: Color(0x73000000), blurRadius: 50, offset: Offset(0, 20))]
            : const [
                BoxShadow(color: Color(0x1A123C2A), blurRadius: 50, offset: Offset(0, 20)),
                BoxShadow(color: Color(0x0A123C2A), blurRadius: 6, offset: Offset(0, 2)),
              ],
      ),
      child: child,
    );
  }
}

/// Fades and lifts its child into place once, like the design's "rise".
class AuthRise extends StatelessWidget {
  const AuthRise({super.key, required this.child, this.delay = Duration.zero});

  final Widget child;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    if (!motionAllowed(context)) return child;
    const run = Duration(milliseconds: 750);
    final total = run + delay;
    final start = delay.inMilliseconds / total.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      curve: Interval(start, 1, curve: Curves.easeOut),
      child: child,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: child),
      ),
    );
  }
}
