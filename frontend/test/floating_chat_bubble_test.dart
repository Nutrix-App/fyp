import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/navigation/route_names.dart';
import 'package:nutrix/providers/chat_provider.dart';
import 'package:nutrix/widgets/floating_chat_bubble.dart';

import 'support/fake_chat_service.dart';
import 'support/fake_token_storage.dart';

void main() {
  setUp(() {
    // Global visibility flag — reset between tests in this file.
    chatBubbleVisible.value = false;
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
}
