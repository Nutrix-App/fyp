import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrix/widgets/safe_insets_floor.dart';

void main() {
  Widget host({required EdgeInsets phone, required bool enabled}) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: const Size(390, 844), padding: phone, viewPadding: phone),
          child: SafeInsetsFloor(
            enabled: enabled,
            child: const Scaffold(body: SafeArea(child: SizedBox.expand(key: Key('content')))),
          ),
        ),
      );

  testWidgets('in a browser (no insets) every SafeArea keeps clear of the notch and gesture bar', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(host(phone: EdgeInsets.zero, enabled: true));
    final rect = tester.getRect(find.byKey(const Key('content')));
    expect(rect.top, 44);
    expect(rect.bottom, 844 - 20);
  });

  testWidgets("a phone's own bigger insets are kept", (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(host(phone: const EdgeInsets.only(top: 59, bottom: 34), enabled: true));
    final rect = tester.getRect(find.byKey(const Key('content')));
    expect(rect.top, 59);
    expect(rect.bottom, 844 - 34);
  });

  testWidgets('switched off (phone apps), nothing changes', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(host(phone: EdgeInsets.zero, enabled: false));
    expect(tester.getRect(find.byKey(const Key('content'))).top, 0);
  });
}
