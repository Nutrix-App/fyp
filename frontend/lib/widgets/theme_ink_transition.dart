import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'brand_motion.dart';

/// Reaches the app-wide [ThemeInkHost] (it sits in MaterialApp's builder).
final GlobalKey<ThemeInkHostState> themeInkHostKey = GlobalKey<ThemeInkHostState>();

/// Switches the theme with a short cross-fade: the old screen fades into the
/// new theme. [from] (the switch's position) is kept for callers but no longer
/// used. Without a host (tests), or when the phone asks for reduced motion,
/// the theme just changes.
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
/// as it is, applies the new theme underneath, and fades the picture out.
/// (The earlier wavy ink circle took 1.7 s and looked artificial; the user
/// asked for something quicker and more normal, 2026-12-25.)
class ThemeInkHost extends StatefulWidget {
  const ThemeInkHost({super.key, required this.child});

  final Widget child;

  /// How long the old screen takes to fade out.
  static const duration = Duration(milliseconds: 300);

  @override
  State<ThemeInkHost> createState() => ThemeInkHostState();
}

class ThemeInkHostState extends State<ThemeInkHost> with SingleTickerProviderStateMixin {
  final _boundaryKey = GlobalKey();
  late final AnimationController _ink;
  ui.Image? _snapshot;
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
      setState(() => _snapshot = picture);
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
                  painter: _FadePainter(snapshot: snapshot, opacity: 1 - Curves.easeOut.transform(_ink.value)),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Paints the old screen picture at [opacity] over the new theme.
class _FadePainter extends CustomPainter {
  _FadePainter({required this.snapshot, required this.opacity});

  final ui.Image snapshot;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0) return;
    canvas.drawImageRect(
      snapshot,
      Rect.fromLTWH(0, 0, snapshot.width.toDouble(), snapshot.height.toDouble()),
      Offset.zero & size,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(0, 0, 0, opacity.clamp(0.0, 1.0)),
    );
  }

  @override
  bool shouldRepaint(covariant _FadePainter old) => old.opacity != opacity || old.snapshot != snapshot;
}
