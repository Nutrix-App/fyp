import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/app_colors.dart';

/// What the download button is showing.
enum DownloadButtonState { idle, working, done }

/// "Button to progress": tap, and the button itself fills up like a progress
/// bar; when the file is saved it shrinks into a circle and a tick draws in,
/// then it turns back into the button.
///
/// [progress] is the real progress (0..1) when it is known. While the server
/// is still building the file the bar creeps forward on its own, so it never
/// looks stuck, but it only reaches the end once [state] is [done].
class ProgressDownloadButton extends StatefulWidget {
  const ProgressDownloadButton({
    super.key,
    required this.label,
    required this.icon,
    required this.state,
    required this.onPressed,
    this.progress = 0,
    this.workingLabel = 'Preparing',
    this.doneLabel = 'Saved',
    this.onFinished,
  });

  final String label;
  final IconData icon;
  final DownloadButtonState state;
  final double progress;

  /// Null makes the button disabled (e.g. while another action runs).
  final VoidCallback? onPressed;
  final String workingLabel;
  final String doneLabel;

  /// Called when the tick has shown and the button is back to normal.
  final VoidCallback? onFinished;

  @override
  State<ProgressDownloadButton> createState() => _ProgressDownloadButtonState();
}

class _ProgressDownloadButtonState extends State<ProgressDownloadButton> with TickerProviderStateMixin {
  static const double _height = 52;

  /// How far the bar creeps by itself while waiting (never to the end).
  static const double _creepLimit = 0.72;

  late final Ticker _ticker;
  Duration _started = Duration.zero;
  Duration _last = Duration.zero;
  double _shown = 0;

  /// Shrink to a circle, draw the tick, hold, grow back.
  late final AnimationController _finish;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _finish = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.onFinished?.call();
          if (mounted) {
            setState(() {
              _shown = 0;
              _finish.value = 0;
            });
          }
        }
      });
    if (widget.state == DownloadButtonState.working) _startWorking();
  }

  @override
  void didUpdateWidget(ProgressDownloadButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state == oldWidget.state) return;
    switch (widget.state) {
      case DownloadButtonState.working:
        _finish.value = 0;
        _startWorking();
      case DownloadButtonState.done:
        if (!_motion) {
          // No animations: straight back to the button.
          _ticker.stop();
          _shown = 0;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) widget.onFinished?.call();
          });
        } else if (!_ticker.isActive) {
          _ticker.start();
        }
      case DownloadButtonState.idle:
        _ticker.stop();
        _finish.stop();
        _finish.value = 0;
        _shown = 0;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _finish.dispose();
    super.dispose();
  }

  bool get _motion => !(MediaQuery.maybeOf(context)?.disableAnimations ?? false);

  void _startWorking() {
    _shown = 0;
    _started = Duration.zero;
    _last = Duration.zero;
    if (_ticker.isActive) _ticker.stop();
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    final waited = (elapsed - _started).inMicroseconds / 1e6;
    final done = widget.state == DownloadButtonState.done;
    final creep = _creepLimit * (1 - math.exp(-waited / 3.5));
    final goal = done ? 1.0 : math.max(creep, math.min(widget.progress, 0.96));
    setState(() => _shown += (goal - _shown) * math.min(1.0, dt * (done ? 7 : 4)));
    if (done && _shown > 0.995) {
      _ticker.stop();
      _shown = 1;
      _finish.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.accentOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onAccent = isDark ? const Color(0xFF0B1210) : Colors.white;
    final enabled = widget.onPressed != null && widget.state == DownloadButtonState.idle;
    final busy = widget.state != DownloadButtonState.idle;

    return Semantics(
      button: true,
      enabled: enabled,
      label: busy ? '${widget.workingLabel} ${(_shown * 100).round()}%' : widget.label,
      child: AnimatedBuilder(
        animation: _finish,
        builder: (context, _) {
          final f = _finish.value;
          // 0 → 0.22: shrink to a circle; 0.82 → 1: grow back.
          final shrink = f < 0.22
              ? Curves.easeInOutCubic.transform((f / 0.22).clamp(0.0, 1.0))
              : f > 0.82
                  ? 1 - Curves.easeInOutCubic.transform(((f - 0.82) / 0.18).clamp(0.0, 1.0))
                  : 1.0;
          final tick = Curves.easeOutCubic.transform(((f - 0.2) / 0.25).clamp(0.0, 1.0));
          final tickFade = f > 0.8 ? 1 - ((f - 0.8) / 0.08).clamp(0.0, 1.0) : 1.0;
          final finishing = f > 0;

          return LayoutBuilder(
            builder: (context, box) {
              final full = box.maxWidth.isFinite ? box.maxWidth : 320.0;
              final width = full - (full - _height) * shrink;
              return Center(
                child: GestureDetector(
                  onTap: enabled ? widget.onPressed : null,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: widget.onPressed == null && !busy ? 0.5 : 1,
                    child: Container(
                      width: width,
                      height: _height,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: busy && !finishing ? accent.withValues(alpha: isDark ? 0.22 : 0.16) : accent,
                        borderRadius: BorderRadius.circular(_height / 2 * (0.62 + 0.38 * math.max(shrink, busy ? 1 : 0))),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.28),
                            blurRadius: 14,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (busy && !finishing)
                            Positioned(
                              left: 0,
                              top: 0,
                              bottom: 0,
                              width: width * _shown,
                              child: DecoratedBox(decoration: BoxDecoration(color: accent)),
                            ),
                          if (!busy)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(widget.icon, size: 20, color: onAccent),
                                const SizedBox(width: 8),
                                Text(
                                  widget.label,
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: onAccent),
                                ),
                              ],
                            )
                          else if (!finishing)
                            Text(
                              widget.state == DownloadButtonState.done && _shown > 0.95
                                  ? widget.doneLabel
                                  : '${widget.workingLabel}… ${(_shown * 100).round()}%',
                              key: const Key('download-progress-label'),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _shown > 0.5 ? onAccent : AppColors.textPrimaryOf(context),
                              ),
                            )
                          else
                            Opacity(
                              opacity: tickFade,
                              child: CustomPaint(
                                key: const Key('download-tick'),
                                size: const Size(26, 26),
                                painter: _TickPainter(progress: tick, color: onAccent),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _TickPainter extends CustomPainter {
  _TickPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final path = Path()
      ..moveTo(size.width * 0.16, size.height * 0.54)
      ..lineTo(size.width * 0.42, size.height * 0.78)
      ..lineTo(size.width * 0.86, size.height * 0.26);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TickPainter old) => old.progress != progress || old.color != color;
}
