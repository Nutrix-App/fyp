import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../models/insight.dart';
import '../theme/app_colors.dart';
import 'insight_card.dart';

/// Home's insights as a stack of toasts: the first card in front and up to
/// two more peeking out underneath. A tap spreads them all out (one below the
/// other); another tap folds them back.
class InsightToastStack extends StatefulWidget {
  const InsightToastStack({super.key, required this.insights});

  final List<Insight> insights;

  static const duration = Duration(milliseconds: 520);

  @override
  State<InsightToastStack> createState() => _InsightToastStackState();
}

class _InsightToastStackState extends State<InsightToastStack> with SingleTickerProviderStateMixin {
  late final AnimationController _open;
  late final CurvedAnimation _curve;

  @override
  void initState() {
    super.initState();
    _open = AnimationController(vsync: this, duration: InsightToastStack.duration);
    _curve = CurvedAnimation(parent: _open, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInOutCubic);
  }

  @override
  void dispose() {
    _curve.dispose();
    _open.dispose();
    super.dispose();
  }

  bool get _expanded => _open.status == AnimationStatus.forward || _open.status == AnimationStatus.completed;

  void _toggle() {
    if (widget.insights.length < 2) return;
    setState(() {
      if (_expanded) {
        _open.reverse();
      } else {
        _open.forward();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.insights.length;
    final accent = AppColors.accentOf(context);
    return Semantics(
      button: count > 1,
      label: count > 1 ? (_expanded ? 'Show fewer insights' : 'Show all $count insights') : null,
      child: GestureDetector(
        key: const Key('insight-stack'),
        behavior: HitTestBehavior.opaque,
        onTap: _toggle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnimatedBuilder(
              animation: _curve,
              builder: (context, _) => ToastStackLayout(
                expand: _curve.value,
                children: [
                  for (final insight in widget.insights)
                    InsightCard(insight: insight, compact: true, opaque: true),
                ],
              ),
            ),
            if (count > 1) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _expanded ? 'Show less' : 'Tap to see all $count',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: accent),
                  ),
                  const SizedBox(width: 2),
                  RotationTransition(
                    turns: Tween<double>(begin: 0, end: 0.5).animate(_curve),
                    child: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: accent),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Lays its children out as a toast stack. [expand] 0 = folded (first child
/// in front, the next ones scaled down and peeking [peek] px below it, only
/// [maxPeeking] of them showing), 1 = spread out one below the other with
/// [gap] between them. Values in between move smoothly from one to the other.
class ToastStackLayout extends MultiChildRenderObjectWidget {
  const ToastStackLayout({
    super.key,
    required this.expand,
    required super.children,
    this.peek = 10,
    this.gap = 10,
    this.maxPeeking = 2,
  });

  final double expand;
  final double peek;
  final double gap;
  final int maxPeeking;

  @override
  RenderToastStack createRenderObject(BuildContext context) =>
      RenderToastStack(expand: expand, peek: peek, gap: gap, maxPeeking: maxPeeking);

  @override
  void updateRenderObject(BuildContext context, RenderToastStack renderObject) {
    renderObject
      ..expand = expand
      ..peek = peek
      ..gap = gap
      ..maxPeeking = maxPeeking;
  }
}

class _ToastParentData extends ContainerBoxParentData<RenderBox> {
  double scale = 1;
  double opacity = 1;
}

class RenderToastStack extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _ToastParentData>, RenderBoxContainerDefaultsMixin<RenderBox, _ToastParentData> {
  RenderToastStack({required double expand, required double peek, required double gap, required int maxPeeking})
    : _expand = expand,
      _peek = peek,
      _gap = gap,
      _maxPeeking = maxPeeking;

  double _expand;
  set expand(double v) {
    if (v == _expand) return;
    _expand = v;
    markNeedsLayout();
  }

  double _peek;
  set peek(double v) {
    if (v == _peek) return;
    _peek = v;
    markNeedsLayout();
  }

  double _gap;
  set gap(double v) {
    if (v == _gap) return;
    _gap = v;
    markNeedsLayout();
  }

  int _maxPeeking;
  set maxPeeking(int v) {
    if (v == _maxPeeking) return;
    _maxPeeking = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ToastParentData) child.parentData = _ToastParentData();
  }

  List<RenderBox> get _children {
    final list = <RenderBox>[];
    var child = firstChild;
    while (child != null) {
      list.add(child);
      child = childAfter(child);
    }
    return list;
  }

  @override
  void performLayout() {
    final children = _children;
    final width = constraints.maxWidth;
    if (children.isEmpty) {
      size = constraints.constrain(Size(width, 0));
      return;
    }
    for (final child in children) {
      child.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
    }
    final front = children.first.size.height;
    final t = _expand.clamp(0.0, 1.0);
    var spreadTop = 0.0;
    for (var i = 0; i < children.length; i++) {
      final child = children[i];
      final h = child.size.height;
      final pd = child.parentData! as _ToastParentData;
      final shown = i <= _maxPeeking;
      // Folded: bottoms line up under the front card, each one [peek] lower.
      final foldedTop = front + (shown ? i : _maxPeeking) * _peek - h;
      pd.offset = Offset(0, lerpDouble(foldedTop, spreadTop, t)!);
      pd.scale = lerpDouble(1 - 0.05 * (shown ? i : _maxPeeking), 1, t)!;
      pd.opacity = shown ? 1 : t;
      spreadTop += h + _gap;
    }
    final folded = front + (children.length - 1).clamp(0, _maxPeeking) * _peek;
    final spread = spreadTop - _gap;
    size = constraints.constrain(Size(width, lerpDouble(folded, spread, t)!));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    // Back to front: the first child is painted last, on top.
    for (final child in _children.reversed) {
      final pd = child.parentData! as _ToastParentData;
      if (pd.opacity <= 0) continue;
      final h = child.size.height;
      final w = child.size.width;
      // Shrink around the bottom centre so the peeking edge stays in place.
      final matrix = Matrix4.identity()
        ..translateByDouble(w / 2, h, 0, 1)
        ..scaleByDouble(pd.scale, pd.scale, 1, 1)
        ..translateByDouble(-w / 2, -h, 0, 1);
      void paintChild(PaintingContext c, Offset o) =>
          c.pushTransform(needsCompositing, o + pd.offset, matrix, (cc, oo) => cc.paintChild(child, oo));
      if (pd.opacity >= 1) {
        paintChild(context, offset);
      } else {
        context.pushOpacity(offset, (pd.opacity * 255).round(), paintChild);
      }
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
