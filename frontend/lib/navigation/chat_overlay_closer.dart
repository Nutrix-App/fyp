import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../providers/chat_provider.dart';

/// Closes NutriBot's chat overlay whenever the app moves to another screen
/// (a bottom-bar tab, a push, a pop). The overlay leaves the bottom bar
/// tappable on purpose, so without this the chat stayed on top of the screen
/// the user had just opened.
class ChatOverlayCloser extends NavigatorObserver {
  void _close() {
    final context = navigator?.context;
    if (context == null) return;
    // After the frame: navigation can be reported while the tree is building.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      try {
        Provider.of<ChatProvider>(context, listen: false).closeOverlay();
      } on ProviderNotFoundException {
        // No chat in this tree (tests): nothing to close.
      }
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _close();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _close();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _close();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _close();
}

/// The one instance the app's Navigator uses.
final chatOverlayCloser = ChatOverlayCloser();
