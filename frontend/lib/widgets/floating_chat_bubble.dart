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
    return ValueListenableBuilder<bool>(
      valueListenable: chatBubbleVisible,
      builder: (context, visible, _) {
        final overlayOpen = context.select<ChatProvider, bool>((p) => p.overlayOpen);
        if (!visible || overlayOpen) return const SizedBox.shrink();

        final height = MediaQuery.of(context).size.height;
        // Lower third of the screen, on the right edge, clear of the
        // bottom nav bar + centre FAB.
        final bottom = (height * 0.22).clamp(96.0, 260.0);

        return Positioned(
          right: 16,
          bottom: bottom,
          child: _BubbleButton(
            onTap: () {
              final navContext = appNavigatorKey.currentContext;
              if (navContext != null) showChatSheet(navContext);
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
    return Semantics(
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
