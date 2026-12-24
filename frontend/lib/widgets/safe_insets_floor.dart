import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

/// Makes sure every screen keeps clear of a phone's notch / status bar and
/// its bottom gesture bar.
///
/// A phone app gets these insets from the phone itself. In a browser (Chrome,
/// also its phone preview) they are always 0, so screens drew right under the
/// notch. Here the insets are raised to at least [top] / [bottom] (only on
/// the web by default), and every `SafeArea` in the app keeps that space.
class SafeInsetsFloor extends StatelessWidget {
  const SafeInsetsFloor({
    super.key,
    required this.child,
    this.top = 44,
    this.bottom = 20,
    this.enabled = kIsWeb,
  });

  final Widget child;
  final double top;
  final double bottom;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.maybeOf(context);
    if (!enabled || media == null) return child;
    EdgeInsets raise(EdgeInsets e) => e.copyWith(top: math.max(e.top, top), bottom: math.max(e.bottom, bottom));
    return MediaQuery(
      data: media.copyWith(padding: raise(media.padding), viewPadding: raise(media.viewPadding)),
      child: child,
    );
  }
}
