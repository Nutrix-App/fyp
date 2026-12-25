import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Round back button used at the top of every inner page: a green arrow in
/// a soft circle (white in light mode, faint white in dark mode).
class CircleBackButton extends StatelessWidget {
  const CircleBackButton({super.key, this.onTap, this.tooltip = 'Back'});

  /// Defaults to `Navigator.maybePop`.
  final VoidCallback? onTap;
  final String tooltip;

  static const double size = 40;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: dark ? Colors.white.withValues(alpha: 0.08) : Colors.white,
        shape: const CircleBorder(),
        elevation: dark ? 0 : 1,
        shadowColor: const Color(0x33102A1E),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap ?? () => Navigator.of(context).maybePop(),
          child: SizedBox.square(
            dimension: size,
            child: Icon(Icons.arrow_back_rounded, size: 20, color: AppColors.accentOf(context)),
          ),
        ),
      ),
    );
  }
}

/// Header of an inner page: round green back button on the left, the
/// page's name in green exactly in the middle, and an optional [trailing]
/// widget on the right (a Save button, the avatar, an item count).
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.onBack, this.trailing, this.sideSpace = 52});

  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;

  /// Room kept clear on both sides of the title; raise it for a wide [trailing].
  final double sideSpace;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: sideSpace),
            child: Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.accentOf(context)),
            ),
          ),
          Align(alignment: Alignment.centerLeft, child: CircleBackButton(onTap: onBack)),
          if (trailing != null) Align(alignment: Alignment.centerRight, child: trailing),
        ],
      ),
    );
  }
}

/// [PageHeader] as an app bar, for screens built on `Scaffold.appBar`.
PreferredSizeWidget pageAppBar(BuildContext context, String title, {VoidCallback? onBack}) {
  return PreferredSize(
    preferredSize: const Size.fromHeight(64),
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: PageHeader(title: title, onBack: onBack),
      ),
    ),
  );
}
