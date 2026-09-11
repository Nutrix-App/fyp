import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/providers/chat_provider.dart';
import 'package:nutrix/widgets/chat_sheet.dart';

import 'support/fake_chat_service.dart';
import 'support/fake_token_storage.dart';

void main() {
  Widget wrap(ChatProvider provider) => ChangeNotifierProvider<ChatProvider>.value(
    value: provider,
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showChatSheet(context),
              child: const Text('Open chat'),
            ),
          ),
        ),
      ),
    ),
  );

  Future<ChatProvider> openSheet(
    WidgetTester tester, {
    String reply = 'Aaj theek raha!',
    List<Map<String, dynamic>> conversations = const [],
    Map<String, Map<String, dynamic>> conversationDetails = const {},
    Duration sendDelay = Duration.zero,
  }) async {
    final provider = ChatProvider(
      service: fakeChatService(
        reply: reply,
        conversations: conversations,
        conversationDetails: conversationDetails,
        delay: sendDelay,
      ),
      tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
    );
    await tester.pumpWidget(wrap(provider));
    await tester.tap(find.text('Open chat'));
    await tester.pumpAndSettle();
    return provider;
  }

  testWidgets('opening the sheet shows the header, greeting, and suggested prompts', (tester) async {
    final provider = await openSheet(tester);

    expect(find.byKey(const Key('chatSheetTitle')), findsOneWidget);
    expect(find.textContaining("Hi! Main NutriBot hoon"), findsOneWidget);
    expect(find.text('Aaj kaisa raha?'), findsOneWidget);
    expect(find.text('Is hafte ka pattern dikhao'), findsOneWidget);
    expect(provider.overlayOpen, isTrue); // set while the sheet is showing
  });

  testWidgets('tapping the scrim (outside the sheet) closes it and clears overlayOpen', (
    tester,
  ) async {
    final provider = await openSheet(tester);
    expect(find.byKey(const Key('chatSheetTitle')), findsOneWidget);

    // Tap the dimmed area above the 80%-height sheet.
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();

    expect(find.text('NutriBot'), findsNothing);
    expect(provider.overlayOpen, isFalse);
  });

  testWidgets('the close (X) button closes the sheet', (tester) async {
    await openSheet(tester);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.text('NutriBot'), findsNothing);
  });

  testWidgets('tapping a suggested prompt sends it and shows the bot reply', (tester) async {
    await openSheet(
      tester,
      reply: 'Aaj 1800 kcal log hui hain.',
      sendDelay: const Duration(milliseconds: 100), // keeps isSending true across one pump
    );

    await tester.tap(find.text('Aaj kaisa raha?'));
    await tester.pump(); // user bubble + "thinking" appear
    expect(find.text('NutriBot is thinking…'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('Aaj kaisa raha?'), findsWidgets); // chip + sent bubble
    expect(find.text('Aaj 1800 kcal log hui hain.'), findsOneWidget);
  });

  testWidgets('typing and sending a message via the input bar works', (tester) async {
    await openSheet(tester, reply: 'Theek hai!');

    await tester.enterText(find.byType(TextField), 'How many calories today?');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    expect(find.text('How many calories today?'), findsOneWidget);
    expect(find.text('Theek hai!'), findsOneWidget);
  });

  testWidgets('"New Chat" resets to a fresh greeting', (tester) async {
    await openSheet(tester, reply: 'reply one');

    await tester.enterText(find.byType(TextField), 'first message');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(find.text('reply one'), findsOneWidget);

    await tester.tap(find.byTooltip('New chat'));
    await tester.pumpAndSettle();

    expect(find.text('reply one'), findsNothing);
    expect(find.text('first message'), findsNothing);
    expect(find.textContaining("Hi! Main NutriBot hoon"), findsOneWidget);
  });

  testWidgets('the History button loads and shows past conversations', (tester) async {
    await openSheet(
      tester,
      conversations: [
        {
          'id': 'c1',
          'title': 'Weekly check-in',
          'lastMessagePreview': 'Protein thoda kam hai.',
          'messageCount': 4,
          'updatedAt': '2026-09-10T10:00:00.000Z',
        },
        {
          'id': 'c2',
          'title': 'Biryani count',
          'lastMessagePreview': 'Aapne 3 baar biryani khaya.',
          'messageCount': 2,
          'updatedAt': '2026-09-09T10:00:00.000Z',
        },
      ],
    );

    await tester.tap(find.byTooltip('Chat history'));
    await tester.pumpAndSettle();

    expect(find.text('Chat history'), findsOneWidget);
    expect(find.text('Weekly check-in'), findsOneWidget);
    expect(find.text('Biryani count'), findsOneWidget);
  });

  testWidgets('an empty history list shows a friendly empty state', (tester) async {
    await openSheet(tester);
    await tester.tap(find.byTooltip('Chat history'));
    await tester.pumpAndSettle();
    expect(find.text('No past chats yet.'), findsOneWidget);
  });

  testWidgets('back-arrow from history returns to the chat view', (tester) async {
    await openSheet(tester);
    await tester.tap(find.byTooltip('Chat history'));
    await tester.pumpAndSettle();
    expect(find.text('Chat history'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Chat history'), findsNothing);
    expect(find.byKey(const Key('chatSheetTitle')), findsOneWidget);
  });

  testWidgets('selecting a past conversation loads its messages and switches back to chat', (
    tester,
  ) async {
    await openSheet(
      tester,
      conversations: [
        {
          'id': 'c1',
          'title': 'Weekly check-in',
          'lastMessagePreview': 'Pretty solid overall.',
          'messageCount': 2,
          'updatedAt': '2026-09-10T10:00:00.000Z',
        },
      ],
      conversationDetails: {
        'c1': {
          'id': 'c1',
          'title': 'Weekly check-in',
          'messages': [
            {'sender': 'user', 'text': 'How was my week?', 'timestamp': '2026-09-10T09:00:00.000Z'},
            {'sender': 'bot', 'text': 'Pretty solid overall.', 'timestamp': '2026-09-10T09:00:05.000Z'},
          ],
        },
      },
    );

    await tester.tap(find.byTooltip('Chat history'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weekly check-in'));
    await tester.pumpAndSettle();

    // Back on the chat view, with the loaded conversation's messages.
    expect(find.text('Chat history'), findsNothing);
    expect(find.text('How was my week?'), findsOneWidget);
    expect(find.text('Pretty solid overall.'), findsOneWidget);
  });

  testWidgets('a send failure shows an inline error with a working Retry', (tester) async {
    final provider = ChatProvider(
      service: failingChatService(statusCode: 502, message: "NutriBot couldn't respond right now."),
      tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
    );
    await tester.pumpWidget(wrap(provider));
    await tester.tap(find.text('Open chat'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    expect(find.text("NutriBot couldn't respond right now."), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}
