import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/navigation/route_names.dart';
import 'package:nutrix/providers/chat_provider.dart';
import 'package:nutrix/widgets/app_bottom_nav.dart';
import 'package:nutrix/widgets/floating_chat_bubble.dart';

import 'support/fake_chat_service.dart';
import 'support/fake_token_storage.dart';

void main() {
  setUp(() {
    // Global visibility flag — reset between tests in this file.
    chatBubbleVisible.value = false;
    // These tests use a plain screen; pretend it has the bottom nav.
    bottomNavOnScreen.value = true;
  });

  Widget wrap(ChatProvider provider) => ChangeNotifierProvider<ChatProvider>.value(
    value: provider,
    child: MaterialApp(
      navigatorKey: appNavigatorKey,
      builder: (context, child) => ChatBubbleHost(child: child ?? const SizedBox.shrink()),
      home: const Scaffold(body: Center(child: Text('Screen content'))),
    ),
  );

  final bubbleIcon = find.byIcon(Icons.forum_rounded);

  testWidgets('hidden by default (chatBubbleVisible starts false)', (tester) async {
    final provider = ChatProvider(
      service: fakeChatService(),
      tokenStorage: FakeTokenStorage()..savedToken = 't',
    );
    await tester.pumpWidget(wrap(provider));
    expect(bubbleIcon, findsNothing);
  });

  testWidgets('shows once chatBubbleVisible is set true', (tester) async {
    final provider = ChatProvider(
      service: fakeChatService(),
      tokenStorage: FakeTokenStorage()..savedToken = 't',
    );
    await tester.pumpWidget(wrap(provider));

    chatBubbleVisible.value = true;
    await tester.pump();

    expect(bubbleIcon, findsOneWidget);
  });

  testWidgets('hides again while the chat overlay itself is open', (tester) async {
    final provider = ChatProvider(
      service: fakeChatService(),
      tokenStorage: FakeTokenStorage()..savedToken = 't',
    );
    await tester.pumpWidget(wrap(provider));
    chatBubbleVisible.value = true;
    await tester.pump();
    expect(bubbleIcon, findsOneWidget);

    provider.setOverlayOpen(true);
    await tester.pump();
    expect(bubbleIcon, findsNothing);

    provider.setOverlayOpen(false);
    await tester.pump();
    expect(bubbleIcon, findsOneWidget);
  });

  testWidgets('tapping the bubble opens the chat sheet', (tester) async {
    final provider = ChatProvider(
      service: fakeChatService(),
      tokenStorage: FakeTokenStorage()..savedToken = 't',
    );
    await tester.pumpWidget(wrap(provider));
    chatBubbleVisible.value = true;
    await tester.pump();

    await tester.tap(bubbleIcon);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('chatSheetTitle')), findsOneWidget);
  });

  group('only on screens with the bottom nav', () {
    Widget navScreen() => Scaffold(
      body: const Center(child: Text('Tab screen')),
      bottomNavigationBar: AppBottomNav(
        current: AppTab.home,
        onHomeTap: () {},
        onHistoryTap: () {},
        onExerciseTap: () {},
        onProfileTap: () {},
      ),
    );

    Widget app(ChatProvider provider, Widget home) => ChangeNotifierProvider<ChatProvider>.value(
      value: provider,
      child: MaterialApp(
        navigatorKey: appNavigatorKey,
        builder: (context, child) => ChatBubbleHost(child: child ?? const SizedBox.shrink()),
        home: home,
      ),
    );

    ChatProvider newProvider() =>
        ChatProvider(service: fakeChatService(), tokenStorage: FakeTokenStorage()..savedToken = 't');

    setUp(() {
      chatBubbleVisible.value = true;
      bottomNavOnScreen.value = false;
    });

    testWidgets('hidden on a screen without the bottom nav', (tester) async {
      await tester.pumpWidget(app(newProvider(), const Scaffold(body: Text('No nav here'))));
      await tester.pump();
      expect(bubbleIcon, findsNothing);
    });

    testWidgets('shown on a tab screen, hidden on a screen pushed over it, back on return', (tester) async {
      await tester.pumpWidget(app(newProvider(), navScreen()));
      await tester.pump();
      expect(bubbleIcon, findsOneWidget);

      appNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Manual Log'))),
      );
      await tester.pumpAndSettle();
      expect(find.text('Manual Log'), findsOneWidget);
      expect(bubbleIcon, findsNothing);

      appNavigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('Tab screen'), findsOneWidget);
      expect(bubbleIcon, findsOneWidget);
    });

    testWidgets('hidden while a bottom sheet is open over a tab screen', (tester) async {
      await tester.pumpWidget(app(newProvider(), navScreen()));
      await tester.pump();
      expect(bubbleIcon, findsOneWidget);

      showModalBottomSheet<void>(
        context: appNavigatorKey.currentContext!,
        builder: (_) => const SizedBox(height: 200, child: Text('Add a meal')),
      );
      await tester.pumpAndSettle();
      expect(bubbleIcon, findsNothing);

      appNavigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(bubbleIcon, findsOneWidget);
    });
  });

  testWidgets('the bubble keeps its own label in the screen-reader tree', (tester) async {
    final handle = tester.ensureSemantics();
    final provider = ChatProvider(service: fakeChatService(), tokenStorage: FakeTokenStorage()..savedToken = 't');
    await tester.pumpWidget(wrap(provider));
    chatBubbleVisible.value = true;
    await tester.pump();

    // The label sits on a 56x56 node, not on the whole screen. Before the
    // fix it merged into the root, so tapping empty space opened the chat.
    final node = tester.getSemantics(find.bySemanticsLabel('Open NutriBot chat'));
    expect(node.rect.width, lessThan(100));
    expect(node.rect.height, lessThan(100));
    final screenText = tester.getSemantics(find.text('Screen content'));
    expect(screenText.label, isNot(contains('Open NutriBot chat')));
    handle.dispose();
  });
}
