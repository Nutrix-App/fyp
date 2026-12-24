import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../theme/app_colors.dart';

/// The app's on/off switch. The round thumb stretches when pressed and while
/// it slides, then settles with a soft spring ("toggle squash").
///
/// Same use as Flutter's [Switch]: pass [value] and [onChanged]; a null
/// [onChanged] makes it disabled (greyed, no taps).
class SquashSwitch extends StatefulWidget {
  const SquashSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  State<SquashSwitch> createState() => _SquashSwitchState();
}

class _SquashSwitchState extends State<SquashSwitch> with TickerProviderStateMixin {
  static const double _trackWidth = 52;
  static const double _trackHeight = 32;
  static const double _pad = 4;
  static const double _thumb = _trackHeight - _pad * 2;

  // A soft spring: a little overshoot, no wobble that keeps going.
  static const SpringDescription _spring = SpringDescription(mass: 1, stiffness: 380, damping: 24);

  late final AnimationController _position;
  late final AnimationController _press;
  bool _dragging = false;
  double? _target;

  bool get _enabled => widget.onChanged != null;

  @override
  void initState() {
    super.initState();
    _position = AnimationController.unbounded(vsync: this, value: widget.value ? 1 : 0);
    _press = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
      reverseDuration: const Duration(milliseconds: 260),
    );
  }

  @override
  void didUpdateWidget(SquashSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_dragging) _settleTo(widget.value);
  }

  @override
  void dispose() {
    _position.dispose();
    _press.dispose();
    super.dispose();
  }

  bool get _motion => !(MediaQuery.maybeOf(context)?.disableAnimations ?? false);

  void _settleTo(bool on, {double velocity = 0}) {
    final target = on ? 1.0 : 0.0;
    // Already springing there: keep the motion it has.
    if (_position.isAnimating && _target == target) return;
    _target = target;
    if (!_motion) {
      _position.value = target;
      return;
    }
    _position.animateWith(SpringSimulation(_spring, _position.value, target, velocity));
  }

  // After asking the parent to change, follow whatever value it really has
  // (a failed save keeps the old value, and the thumb springs back).
  void _followParent() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_dragging) _settleTo(widget.value);
    });
  }

  void _toggle() {
    if (!_enabled) return;
    final next = !widget.value;
    _settleTo(next, velocity: next ? 2 : -2);
    widget.onChanged!(next);
    _followParent();
  }

  void _pressDown() {
    if (_enabled && _motion) _press.forward();
  }

  void _pressUp() {
    if (_motion) _press.reverse();
  }

  void _dragStart(DragStartDetails _) {
    if (!_enabled) return;
    _dragging = true;
    _position.stop();
    _pressDown();
  }

  void _dragUpdate(DragUpdateDetails details) {
    if (!_dragging) return;
    final travel = _trackWidth - _pad * 2 - _thumb;
    _position.value = (_position.value + details.delta.dx / travel).clamp(0.0, 1.0);
  }

  void _dragEnd(DragEndDetails details) {
    if (!_dragging) return;
    _dragging = false;
    _pressUp();
    final travel = _trackWidth - _pad * 2 - _thumb;
    final velocity = details.velocity.pixelsPerSecond.dx / travel;
    final on = velocity.abs() > 4 ? velocity > 0 : _position.value >= 0.5;
    _settleTo(on, velocity: velocity);
    if (on != widget.value) widget.onChanged!(on);
    _followParent();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onColor = AppColors.accentOf(context);
    final offColor = isDark ? const Color(0xFF3A4048) : const Color(0xFFD5DAE0);

    return Semantics(
      toggled: widget.value,
      enabled: _enabled,
      onTap: _enabled ? _toggle : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: _enabled ? _toggle : null,
        onTapDown: _enabled ? (_) => _pressDown() : null,
        onTapUp: _enabled ? (_) => _pressUp() : null,
        onTapCancel: _enabled ? _pressUp : null,
        onHorizontalDragStart: _enabled ? _dragStart : null,
        onHorizontalDragUpdate: _enabled ? _dragUpdate : null,
        onHorizontalDragEnd: _enabled ? _dragEnd : null,
        onHorizontalDragCancel: _enabled
            ? () {
                if (_dragging) _dragEnd(DragEndDetails());
              }
            : null,
        child: SizedBox(
          width: _trackWidth + 8,
          height: 48,
          child: Center(
            child: Opacity(
              opacity: _enabled ? 1 : 0.45,
              child: AnimatedBuilder(
                animation: Listenable.merge([_position, _press]),
                builder: (context, _) => CustomPaint(
                  size: const Size(_trackWidth, _trackHeight),
                  painter: _SquashPainter(
                    position: _position.value,
                    velocity: _position.isAnimating ? _position.velocity : 0,
                    press: Curves.easeOut.transform(_press.value),
                    onColor: onColor,
                    offColor: offColor,
                    thumbColor: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SquashPainter extends CustomPainter {
  _SquashPainter({
    required this.position,
    required this.velocity,
    required this.press,
    required this.onColor,
    required this.offColor,
    required this.thumbColor,
  });

  final double position;
  final double velocity;
  final double press;
  final Color onColor;
  final Color offColor;
  final Color thumbColor;

  static const double _pad = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final t = position.clamp(0.0, 1.0);
    final track = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2));
    canvas.drawRRect(track, Paint()..color = Color.lerp(offColor, onColor, Curves.easeInOut.transform(t))!);

    final base = size.height - _pad * 2;
    // Stretch from pressing, and from moving fast; the faster, the longer.
    final moving = math.min(velocity.abs() / 9, 1.0);
    final stretch = math.max(press * 9, moving * 12);
    final width = base + stretch;
    final height = base - stretch * 0.22;

    // The thumb keeps touching the side it moves from, so it reads as one
    // soft blob stretching across the track.
    final left = _pad + (size.width - _pad * 2 - width) * position;
    final top = (size.height - height) / 2;
    final thumb = RRect.fromRectAndRadius(Rect.fromLTWH(left, top, width, height), Radius.circular(height / 2));

    canvas.drawRRect(
      thumb.shift(const Offset(0, 1)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.drawRRect(thumb, Paint()..color = thumbColor);
  }

  @override
  bool shouldRepaint(_SquashPainter old) =>
      old.position != position ||
      old.velocity != velocity ||
      old.press != press ||
      old.onColor != onColor ||
      old.offColor != offColor;
}
