import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrix/widgets/squash_switch.dart';

Widget _host({required bool value, ValueChanged<bool>? onChanged}) => MaterialApp(
      home: Scaffold(body: Center(child: SquashSwitch(value: value, onChanged: onChanged))),
    );

void main() {
  testWidgets('tap asks to flip the value and the motion settles', (tester) async {
    bool? asked;
    await tester.pumpWidget(_host(value: false, onChanged: (v) => asked = v));
    await tester.tap(find.byType(SquashSwitch));
    await tester.pump(const Duration(milliseconds: 60));
    expect(asked, isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('a disabled switch ignores taps', (tester) async {
    await tester.pumpWidget(_host(value: true));
    await tester.tap(find.byType(SquashSwitch));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(find.byType(SquashSwitch)), matchesSemantics(
      hasToggledState: true,
      isToggled: true,
      hasEnabledState: true,
    ));
  });

  testWidgets('dragging right turns it on', (tester) async {
    bool? asked;
    await tester.pumpWidget(_host(value: false, onChanged: (v) => asked = v));
    await tester.drag(find.byType(SquashSwitch), const Offset(40, 0));
    await tester.pumpAndSettle();
    expect(asked, isTrue);
  });

  testWidgets('a value change from the parent animates and finishes', (tester) async {
    await tester.pumpWidget(_host(value: false, onChanged: (_) {}));
    await tester.pumpWidget(_host(value: true, onChanged: (_) {}));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('with reduced motion the thumb jumps, no animation', (tester) async {
    Widget host(bool v) => MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(body: Center(child: SquashSwitch(value: v, onChanged: (_) {}))),
          ),
        );
    await tester.pumpWidget(host(false));
    await tester.pumpWidget(host(true));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });
}
