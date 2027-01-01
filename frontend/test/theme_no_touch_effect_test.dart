import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrix/theme/app_theme.dart';

// The user asked for no visible touch effect (2027-01-01): no spreading
// ripple and no tint while a button or row is held, in light and dark.
void main() {
  for (final entry in {'light': AppTheme.light, 'dark': AppTheme.dark}.entries) {
    final theme = entry.value;

    test('${entry.key}: ripple and highlight are off', () {
      expect(theme.splashFactory, NoSplash.splashFactory);
      expect(theme.highlightColor, Colors.transparent);
      expect(theme.splashColor, Colors.transparent);
      const pressed = {WidgetState.pressed};
      for (final style in [
        theme.elevatedButtonTheme.style,
        theme.textButtonTheme.style,
        theme.outlinedButtonTheme.style,
        theme.filledButtonTheme.style,
        theme.iconButtonTheme.style,
      ]) {
        expect(style!.overlayColor!.resolve(pressed), Colors.transparent);
        expect(style.splashFactory, NoSplash.splashFactory);
      }
    });

    testWidgets('${entry.key}: holding a button or row paints no ink', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Column(
            children: [
              ElevatedButton(onPressed: () {}, child: const Text('Button')),
              TextButton(onPressed: () {}, child: const Text('Text')),
              ListTile(onTap: () {}, title: const Text('Row')),
            ],
          ),
        ),
      ));
      for (final label in ['Button', 'Text', 'Row']) {
        final gesture = await tester.startGesture(tester.getCenter(find.text(label)));
        await tester.pump(const Duration(milliseconds: 200));
        // The ink layer of the Material under the widget: splashes, ripples
        // and highlights live here. Only a fully transparent highlight is allowed.
        final ink = Material.of(tester.element(find.text(label))) as dynamic;
        final features = (ink.debugInkFeatures as List<InkFeature>?) ?? const <InkFeature>[];
        // InkDecoration is a row's own background colour, not a touch effect.
        final visible = features
            .where((f) => f is! InkDecoration)
            .where((f) => f is! InkHighlight || f.color.a > 0);
        expect(visible, isEmpty, reason: '$label showed a touch effect');
        await gesture.up();
        await tester.pumpAndSettle();
      }
    });
  }
}
