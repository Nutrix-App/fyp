import 'package:flutter/material.dart';

/// Closes the keyboard when the user tries to put it away.
///
/// On a phone Flutter keeps the keyboard open when you tap outside a text
/// box, so it felt stuck. Wrapped around the whole app (main.dart), this
/// closes it when the user:
///  * taps an empty part of the screen. Buttons, chips and text boxes still
///    win their own taps (the deepest widget gets the tap), so tapping Send
///    in the chat keeps the keyboard open for the next message;
///  * drags a list or page (ScrollViewKeyboardDismissBehavior.onDrag).
class KeyboardDismisser extends StatelessWidget {
  const KeyboardDismisser({super.key, required this.child});

  final Widget child;

  static void dismiss() => FocusManager.instance.primaryFocus?.unfocus();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: dismiss,
      excludeFromSemantics: true,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        ),
        child: child,
      ),
    );
  }
}
