import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'brand_motion.dart';

/// Reaches the app-wide [ThemeInkHost] (it sits in MaterialApp's builder).
final GlobalKey<ThemeInkHostState> themeInkHostKey = GlobalKey<ThemeInkHostState>();

/// Switches the theme with the ink transition: the new theme spreads out from
/// [from] (a global position, e.g. the centre of the Theme switch) like ink.
/// Without a host (tests), or when the phone asks for reduced motion, the
/// theme just changes.
Future<void> switchThemeWithInk(BuildContext context, {required Offset from, required VoidCallback apply}) async {
  final host = themeInkHostKey.currentState;
  if (host == null || !motionAllowed(context)) {
    apply();
    return;
  }
  await host.run(from: from, apply: apply);
}

/// The global centre of the widget [context] belongs to.
Offset globalCenterOf(BuildContext context) {
  final box = context.findRenderObject();
  if (box is RenderBox && box.hasSize) return box.localToGlobal(box.size.center(Offset.zero));
  return Offset.zero;
}

/// Wraps the whole app. To change the theme it takes a picture of the screen
/// as it is, applies the new theme underneath, and then wipes the picture
/// away from the tap point with a soft, wavy-edged circle that grows until
/// the whole screen shows the new theme.
class ThemeInkHost extends StatefulWidget {
  const ThemeInkHost({super.key, required this.child});

  final Widget child;

  /// How long the ink takes to cover the screen.
  static const duration = Duration(milliseconds: 1700);

  @override
  State<ThemeInkHost> createState() => ThemeInkHostState();
}

class ThemeInkHostState extends State<ThemeInkHost> with SingleTickerProviderStateMixin {
  final _boundaryKey = GlobalKey();
  late final AnimationController _ink;
  ui.Image? _snapshot;
  Offset _center = Offset.zero;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _ink = AnimationController(vsync: this, duration: ThemeInkHost.duration);
  }

  /// True while the old screen picture is being wiped away.
  bool get isAnimating => _snapshot != null;

  @override
  void dispose() {
    _ink.dispose();
    _snapshot?.dispose();
    super.dispose();
  }

  Future<void> run({required Offset from, required VoidCallback apply}) async {
    if (_busy) {
      apply();
      return;
    }
    _busy = true;
    try {
      final boundary = _boundaryKey.currentContext?.findRenderObject();
      ui.Image? picture;
      if (boundary is RenderRepaintBoundary && boundary.hasSize) {
        try {
          picture = await boundary.toImage(pixelRatio: MediaQuery.devicePixelRatioOf(context));
        } catch (_) {
          picture = null; // no picture (e.g. an old renderer): just switch
        }
      }
      if (!mounted || picture == null) {
        picture?.dispose();
        apply();
        return;
      }
      final hostBox = context.findRenderObject() as RenderBox;
      setState(() {
        _snapshot = picture;
        _center = hostBox.globalToLocal(from);
      });
      apply();
      await _ink.forward(from: 0).orCancel.catchError((_) {});
    } finally {
      if (mounted) {
        final old = _snapshot;
        setState(() => _snapshot = null);
        old?.dispose();
      }
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        RepaintBoundary(key: _boundaryKey, child: widget.child),
        if (snapshot != null)
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _ink,
                builder: (context, _) => CustomPaint(
                  painter: _InkWipePainter(
                    snapshot: snapshot,
                    center: _center,
                    progress: Curves.easeInOutSine.transform(_ink.value),
                    pixelRatio: MediaQuery.devicePixelRatioOf(context),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Paints the old screen picture with an ink-shaped hole that grows from
/// [center]. The hole's edge ripples a little and is feathered, so it reads
/// as ink spreading rather than a hard circle.
class _InkWipePainter extends CustomPainter {
  _InkWipePainter({required this.snapshot, required this.center, required this.progress, required this.pixelRatio});

  final ui.Image snapshot;
  final Offset center;
  final double progress;
  final double pixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.saveLayer(bounds, Paint());
    canvas.drawImageRect(
      snapshot,
      Rect.fromLTWH(0, 0, snapshot.width.toDouble(), snapshot.height.toDouble()),
      bounds,
      Paint()..filterQuality = FilterQuality.medium,
    );
    if (progress > 0) {
      canvas.drawPath(
        inkPath(center, size, progress),
        Paint()
          ..blendMode = BlendMode.clear
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 16 + 22 * (1 - progress)),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _InkWipePainter old) =>
      old.progress != progress || old.snapshot != snapshot || old.center != center;
}

/// The ink blob at [progress] (0..1): a closed, smooth, slightly wavy shape
/// around [center] that is big enough at 1 to cover the whole [size].
@visibleForTesting
Path inkPath(Offset center, Size size, double progress) {
  final corners = [Offset.zero, Offset(size.width, 0), Offset(0, size.height), Offset(size.width, size.height)];
  final farthest = corners.map((c) => (c - center).distance).reduce(math.max);
  // The waves shrink the radius by at most 12%, plus room for the feathered
  // edge, so at the end nothing of the old picture is left.
  final radius = (farthest + 70) / 0.88 * progress;
  const points = 72;
  final wobble = 1 - progress * 0.6; // calmer edge as it fills the screen
  final ring = <Offset>[];
  for (var i = 0; i < points; i++) {
    final a = 2 * math.pi * i / points;
    final wave = 0.06 * math.sin(5 * a + progress * 7) + 0.04 * math.sin(9 * a - progress * 5) + 0.02 * math.sin(14 * a + 1.3);
    final r = radius * (1 + wave * wobble); // wave is within ±0.12
    ring.add(center + Offset(math.cos(a), math.sin(a)) * math.max(r, 0));
  }
  // Smooth closed curve through the midpoints.
  final path = Path();
  Offset mid(int i) => Offset.lerp(ring[i % points], ring[(i + 1) % points], 0.5)!;
  path.moveTo(mid(0).dx, mid(0).dy);
  for (var i = 1; i <= points; i++) {
    final p = ring[i % points];
    final m = mid(i);
    path.quadraticBezierTo(p.dx, p.dy, m.dx, m.dy);
  }
  path.close();
  return path;
}
