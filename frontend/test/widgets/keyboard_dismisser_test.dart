import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrix/widgets/keyboard_dismisser.dart';

void main() {
  Future<FocusNode> pumpPage(WidgetTester tester, {required VoidCallback onSend}) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => KeyboardDismisser(child: child!),
      home: Scaffold(
        body: ListView(
          children: [
            TextField(key: const Key('box'), focusNode: focus),
            ElevatedButton(key: const Key('send'), onPressed: onSend, child: const Text('Send')),
            for (var i = 0; i < 40; i++) SizedBox(height: 60, child: Text('row $i')),
          ],
        ),
      ),
    ));
    await tester.tap(find.byKey(const Key('box')));
    await tester.pump();
    expect(focus.hasFocus, isTrue);
    return focus;
  }

  testWidgets('tapping empty space closes the keyboard', (tester) async {
    final focus = await pumpPage(tester, onSend: () {});
    await tester.tap(find.text('row 3'));
    await tester.pump();
    expect(focus.hasFocus, isFalse);
  });

  testWidgets('tapping a button keeps the keyboard open and still works', (tester) async {
    var sent = 0;
    final focus = await pumpPage(tester, onSend: () => sent++);
    await tester.tap(find.byKey(const Key('send')));
    await tester.pump();
    expect(sent, 1);
    expect(focus.hasFocus, isTrue);
  });

  testWidgets('dragging the list closes the keyboard', (tester) async {
    final focus = await pumpPage(tester, onSend: () {});
    await tester.drag(find.text('row 5'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isFalse);
  });
}
