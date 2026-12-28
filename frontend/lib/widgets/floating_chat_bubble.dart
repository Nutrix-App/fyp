import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../navigation/route_names.dart';
import '../providers/chat_provider.dart';
import '../theme/app_colors.dart';
import 'chat_sheet.dart';

/// Wraps the whole app (installed via `MaterialApp.builder`) so a single
/// persistent NutriBot chat bubble floats above every screen. Visibility
/// is gated by [chatBubbleVisible] (post-auth only) and hidden while the
/// chat overlay itself is open.
class ChatBubbleHost extends StatelessWidget {
  const ChatBubbleHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        child,
        const _FloatingChatBubble(),
      ],
    );
  }
}

class _FloatingChatBubble extends StatelessWidget {
  const _FloatingChatBubble();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([chatBubbleVisible, bottomNavOnScreen]),
      builder: (context, _) {
        final visible = chatBubbleVisible.value && bottomNavOnScreen.value;
        final overlayOpen = context.select<ChatProvider, bool>((p) => p.overlayOpen);
        if (!visible || overlayOpen) return const SizedBox.shrink();

        final mediaQuery = MediaQuery.of(context);
        // Right above the bottom-nav bar — a small fixed gap above
        // AppBottomNav's own rendered height (~76, same clearance
        // chat_sheet.dart's overlay reserves), not scaled with screen
        // height, so it always sits just above the bar rather than
        // floating up into the middle of the screen. Lifted further on
        // devices with a bottom safe-area inset (gesture nav / notch).
        const navClearance = 76.0;
        const gap = 12.0;
        final bottom = navClearance + gap + mediaQuery.padding.bottom;

        return Positioned(
          right: 16,
          bottom: bottom,
          child: _BubbleButton(
            onTap: () {
              // appNavigatorKey.currentContext is the Navigator's own
              // element — above its Overlay in the tree, not below — so
              // `Overlay.of` can't be resolved from it. NavigatorState.overlay
              // gets the OverlayState directly instead (see showChatSheet's
              // `overlay` param doc).
              final navState = appNavigatorKey.currentState;
              if (navState != null) {
                showChatSheet(navState.context, overlay: navState.overlay);
              }
            },
          ),
        );
      },
    );
  }
}

class _BubbleButton extends StatelessWidget {
  const _BubbleButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // container: true keeps this label on the bubble itself. Without it the
    // label merged up into the app's root node, so with a screen reader on,
    // a tap on any empty part of the screen opened the chat.
    return Semantics(
      container: true,
      button: true,
      label: 'Open NutriBot chat',
      child: Material(
        color: AppColors.primary,
        shape: const CircleBorder(),
        elevation: 6,
        shadowColor: Colors.black.withValues(alpha: 0.3),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: const SizedBox(
            width: 56,
            height: 56,
            child: Icon(Icons.forum_rounded, color: Colors.white, size: 24),
          ),
        ),
      ),
    );
  }
}
