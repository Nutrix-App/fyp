import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// A round search button at the side that grows smoothly into a full search
/// box when tapped ("search expand"). The close button empties it and folds
/// it back. While folded, [title] shows in the free space.
class ExpandingSearchField extends StatefulWidget {
  const ExpandingSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.title,
    this.onChanged,
    this.startExpanded = false,
  });

  final TextEditingController controller;
  final String hint;
  final Widget title;
  final ValueChanged<String>? onChanged;

  /// Open (and focused) from the start, e.g. in a sheet made only for search.
  final bool startExpanded;

  @override
  State<ExpandingSearchField> createState() => _ExpandingSearchFieldState();
}

class _ExpandingSearchFieldState extends State<ExpandingSearchField> with SingleTickerProviderStateMixin {
  static const double _height = 52;

  late final AnimationController _open;
  late final CurvedAnimation _curve;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _open = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
      reverseDuration: const Duration(milliseconds: 420),
      value: widget.startExpanded ? 1 : 0,
    );
    _curve = CurvedAnimation(parent: _open, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInOutCubic);
    _focus.addListener(_onFocus);
    if (widget.startExpanded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _focus.dispose();
    _curve.dispose();
    _open.dispose();
    super.dispose();
  }

  bool get _motion => !(MediaQuery.maybeOf(context)?.disableAnimations ?? false);

  void _onFocus() {
    if (_focus.hasFocus) {
      _expand();
    } else if (widget.controller.text.isEmpty && !widget.startExpanded) {
      _collapse();
    }
  }

  void _expand() {
    if (_motion) {
      _open.forward();
    } else {
      _open.value = 1;
    }
  }

  void _collapse() {
    if (_motion) {
      _open.reverse();
    } else {
      _open.value = 0;
    }
  }

  void _openTapped() {
    _expand();
    _focus.requestFocus();
  }

  void _close() {
    final hadText = widget.controller.text.isNotEmpty;
    widget.controller.clear();
    if (hadText) widget.onChanged?.call('');
    _focus.unfocus();
    if (!widget.startExpanded) _collapse();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppColors.accentOf(context);
    final fill = isDark ? AppColors.darkCardElevated : AppColors.surfaceOf(context);

    return SizedBox(
      height: _height,
      child: LayoutBuilder(
        builder: (context, box) => AnimatedBuilder(
          animation: _curve,
          builder: (context, _) {
            final t = _curve.value;
            final width = _height + (box.maxWidth - _height) * t;
            final focused = _focus.hasFocus;
            return Stack(
              children: [
                // The title slides away to the left as the box grows over it.
                Positioned(
                  left: 0,
                  right: _height + 8,
                  top: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    ignoring: t > 0.5,
                    child: Opacity(
                      opacity: (1 - t * 1.6).clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(-24 * t, 0),
                        child: Align(alignment: Alignment.centerLeft, child: widget.title),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  width: width,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Color.lerp(accent.withValues(alpha: isDark ? 0.18 : 0.12), fill, t),
                      borderRadius: BorderRadius.circular(_height / 2),
                      border: Border.all(
                        color: focused ? accent : AppColors.borderOf(context).withValues(alpha: t),
                        width: focused ? 1.5 : 1,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(_height / 2),
                      child: Row(
                        children: [
                          SizedBox(
                            key: const Key('search-expand-button'),
                            width: _height - 2,
                            child: IconButton(
                              tooltip: 'Search food',
                              onPressed: t < 0.5 ? _openTapped : () => _focus.requestFocus(),
                              icon: Icon(
                                Icons.search_rounded,
                                color: Color.lerp(accent, AppColors.textMutedOf(context), t),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Opacity(
                              opacity: ((t - 0.3) / 0.7).clamp(0.0, 1.0),
                              child: TextFormField(
                                controller: widget.controller,
                                focusNode: _focus,
                                textInputAction: TextInputAction.search,
                                onChanged: widget.onChanged,
                                style: TextStyle(fontSize: 15, color: AppColors.textPrimaryOf(context)),
                                decoration: InputDecoration(
                                  hintText: widget.hint,
                                  hintMaxLines: 1,
                                  hintStyle: TextStyle(fontSize: 14, color: AppColors.textMutedOf(context)),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  filled: false,
                                  isCollapsed: true,
                                ),
                              ),
                            ),
                          ),
                          if (t > 0.6)
                            Opacity(
                              opacity: ((t - 0.6) / 0.4).clamp(0.0, 1.0),
                              child: IconButton(
                                key: const Key('search-close-button'),
                                tooltip: 'Close search',
                                onPressed: _close,
                                icon: Icon(Icons.close_rounded, size: 20, color: AppColors.textMutedOf(context)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
