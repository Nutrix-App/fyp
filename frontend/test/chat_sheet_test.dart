import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:nutrix/models/chat.dart';
import 'package:nutrix/navigation/chat_overlay_closer.dart';
import 'package:nutrix/providers/chat_provider.dart';
import 'package:nutrix/services/voice_input.dart';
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

  testWidgets('opening the sheet shows the header, greeting, and suggested prompts', (
    tester,
  ) async {
    final provider = await openSheet(tester);

    expect(find.byKey(const Key('chatSheetTitle')), findsOneWidget);
    expect(find.textContaining("Hi! I'm NutriBot"), findsOneWidget);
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
    expect(find.text('Thinking…'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('Aaj kaisa raha?'), findsWidgets); // chip + sent bubble
    expect(find.text('Aaj 1800 kcal log hui hain.'), findsOneWidget);
  });

  testWidgets('typing and sending a message via the input bar works', (tester) async {
    await openSheet(tester, reply: 'Theek hai!');

    await tester.enterText(find.byType(TextField), 'How many calories today?');
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();

    expect(find.text('How many calories today?'), findsOneWidget);
    expect(find.text('Theek hai!'), findsOneWidget);
  });

  testWidgets('the stop button stops waiting, keeps the message and hides the late reply', (
    tester,
  ) async {
    final provider = await openSheet(
      tester,
      reply: 'Late reply',
      sendDelay: const Duration(seconds: 5),
    );

    await tester.enterText(find.byType(TextField), 'lambi baat');
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Thinking…'), findsOneWidget);
    expect(provider.isSending, isTrue);

    // While waiting the same button is the stop button.
    expect(find.bySemanticsLabel('Stop the reply'), findsOneWidget);
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pump(const Duration(milliseconds: 300));

    expect(provider.isSending, isFalse);
    expect(find.text('Thinking…'), findsNothing);
    expect(find.text('You stopped this reply.'), findsOneWidget);
    expect(find.text('lambi baat'), findsOneWidget);
    // The message box can be used again straight away.
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);

    // The server's reply comes later and is not shown.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Late reply'), findsNothing);
    expect(find.text('You stopped this reply.'), findsOneWidget);
    // The thread still got its id, so the next message goes to the same chat
    // (the fake also delays the history refresh that follows).
    expect(provider.conversationId, isNotNull);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('"New Chat" resets to a fresh greeting', (tester) async {
    await openSheet(tester, reply: 'reply one');

    await tester.enterText(find.byType(TextField), 'first message');
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();
    expect(find.text('reply one'), findsOneWidget);

    await tester.tap(find.byTooltip('New chat'));
    await tester.pumpAndSettle();

    expect(find.text('reply one'), findsNothing);
    expect(find.text('first message'), findsNothing);
    expect(find.textContaining("Hi! I'm NutriBot"), findsOneWidget);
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

  group('chat history (Option 1 design)', () {
    final now = DateTime.now();
    String at(int daysAgo) => DateTime(
      now.year,
      now.month,
      now.day,
      12,
    ).subtract(Duration(days: daysAgo)).toUtc().toIso8601String();
    List<Map<String, dynamic>> chats() => [
      {
        'id': 'a',
        'title': 'Aaj kaisa raha?',
        'lastMessagePreview': 'Aaj 1,240 kcal',
        'messageCount': 2,
        'updatedAt': at(0),
      },
      {
        'id': 'b',
        'title': 'Chai add karo',
        'lastMessagePreview': 'Done! Aap ke **snack** mein add kar diya.',
        'messageCount': 4,
        'updatedAt': at(1),
      },
      {
        'id': 'c',
        'title': 'Army baat suno',
        'lastMessagePreview': 'Lunch mein yeh add kar doon?',
        'messageCount': 2,
        'updatedAt': at(3),
      },
      {
        'id': 'd',
        'title': 'Is hafte ka pattern dikhao',
        'lastMessagePreview': 'Weekly pattern',
        'messageCount': 2,
        'updatedAt': '2025-09-16T10:00:00.000Z',
      },
    ];

    testWidgets('chats are grouped by day, older ones show their date', (tester) async {
      await openSheet(tester, conversations: chats());
      await tester.tap(find.byTooltip('Chat history'));
      await tester.pumpAndSettle();

      for (final label in ['TODAY', 'YESTERDAY', 'THIS WEEK', 'EARLIER']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('16 Sep 2025'), findsOneWidget);
      expect(find.text('Search your chats'), findsOneWidget);
    });

    testWidgets('the preview drops leftover ** marks', (tester) async {
      await openSheet(tester, conversations: chats());
      await tester.tap(find.byTooltip('Chat history'));
      await tester.pumpAndSettle();

      expect(find.text('Done! Aap ke snack mein add kar diya.'), findsOneWidget);
      expect(find.textContaining('**'), findsNothing);
    });

    testWidgets('search filters by title or last message, and can be cleared', (tester) async {
      await openSheet(tester, conversations: chats());
      await tester.tap(find.byTooltip('Chat history'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('chat-history-search')), 'ARMY');
      await tester.pump();
      expect(find.text('Army baat suno'), findsOneWidget);
      expect(find.text('Chai add karo'), findsNothing);

      await tester.enterText(find.byKey(const Key('chat-history-search')), 'snack');
      await tester.pump();
      expect(find.text('Chai add karo'), findsOneWidget);
      expect(find.text('Army baat suno'), findsNothing);

      await tester.enterText(find.byKey(const Key('chat-history-search')), 'xyz');
      await tester.pump();
      expect(find.text('No chats match your search.'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Clear search'));
      await tester.pump();
      expect(find.text('Army baat suno'), findsOneWidget);
      expect(find.text('Chai add karo'), findsOneWidget);
    });

    testWidgets('New chat starts a fresh chat and goes back to it', (tester) async {
      final provider = await openSheet(tester, conversations: chats());
      await tester.enterText(find.byType(TextField).last, 'first message');
      await tester.tap(find.byKey(const Key('chat-send')));
      await tester.pumpAndSettle();
      expect(find.text('first message'), findsOneWidget);

      await tester.tap(find.byTooltip('Chat history'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-history-new-chat')));
      await tester.pumpAndSettle();

      expect(find.text('Chat history'), findsNothing);
      expect(find.text('first message'), findsNothing);
      expect(find.textContaining("Hi! I'm NutriBot"), findsOneWidget);
      expect(provider.conversationId, isNull);
      await tester.pump(const Duration(seconds: 6)); // the history refresh after a reply
    });

    testWidgets('the empty history also offers New chat', (tester) async {
      await openSheet(tester);
      await tester.tap(find.byTooltip('Chat history'));
      await tester.pumpAndSettle();
      expect(find.text('No past chats yet.'), findsOneWidget);
      expect(find.byKey(const Key('chat-history-new-chat')), findsOneWidget);
    });

    testWidgets('dark mode renders the history without errors', (tester) async {
      final provider = ChatProvider(
        service: fakeChatService(conversations: chats()),
        tokenStorage: FakeTokenStorage()..savedToken = 'test-token',
      );
      await tester.pumpWidget(
        ChangeNotifierProvider<ChatProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: ThemeData(brightness: Brightness.dark),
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
        ),
      );
      await tester.tap(find.text('Open chat'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Chat history'));
      await tester.pumpAndSettle();
      expect(find.text('Army baat suno'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('chatHistoryGroup / chatHistoryDate', () {
    final now = DateTime(2026, 12, 25, 18);
    test('sorts a date into Today, Yesterday, This week or Earlier', () {
      expect(chatHistoryGroup(DateTime(2026, 12, 25, 1), now), 'Today');
      expect(chatHistoryGroup(DateTime(2026, 12, 24, 23), now), 'Yesterday');
      expect(chatHistoryGroup(DateTime(2026, 12, 19, 9), now), 'This week');
      expect(chatHistoryGroup(DateTime(2026, 12, 18, 9), now), 'Earlier');
      expect(chatHistoryGroup(null, now), 'Earlier');
    });
    test('shows the year only for another year', () {
      expect(chatHistoryDate(DateTime(2026, 12, 12), now), '12 Dec');
      expect(chatHistoryDate(DateTime(2025, 9, 16), now), '16 Sep 2025');
    });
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
            {
              'sender': 'bot',
              'text': 'Pretty solid overall.',
              'timestamp': '2026-09-10T09:00:05.000Z',
            },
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
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();

    expect(find.text("NutriBot couldn't respond right now."), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('moving to another screen (bottom bar, push or pop) closes the chat', (tester) async {
    final provider = ChatProvider(
      service: fakeChatService(),
      tokenStorage: FakeTokenStorage()..savedToken = 't',
    );
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ChangeNotifierProvider<ChatProvider>.value(
        value: provider,
        child: MaterialApp(
          navigatorKey: navigatorKey,
          navigatorObservers: [ChatOverlayCloser()],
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
      ),
    );
    await tester.tap(find.text('Open chat'));
    await tester.pumpAndSettle();
    expect(provider.overlayOpen, isTrue);

    // What a bottom-bar tab does: open another screen.
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('History screen'))),
    );
    await tester.pumpAndSettle();

    expect(find.text('History screen'), findsOneWidget);
    expect(find.byKey(const Key('chatSheetTitle')), findsNothing);
    expect(provider.overlayOpen, isFalse);

    // Opening it again works, and going back closes it too.
    showChatSheet(navigatorKey.currentContext!, overlay: navigatorKey.currentState!.overlay);
    await tester.pumpAndSettle();
    expect(provider.overlayOpen, isTrue);
    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(provider.overlayOpen, isFalse);
    expect(find.byKey(const Key('chatSheetTitle')), findsNothing);
  });

  testWidgets('signing out (reset) also closes an open chat', (tester) async {
    final provider = await openSheet(tester);
    provider.reset();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chatSheetTitle')), findsNothing);
    expect(provider.overlayOpen, isFalse);
  });

  group('mic (speak your message)', () {
    Future<_FakeVoice> openWithVoice(WidgetTester tester, {bool available = true}) async {
      final voice = _FakeVoice(available: available);
      final provider = ChatProvider(
        service: fakeChatService(),
        tokenStorage: FakeTokenStorage()..savedToken = 't',
      );
      await tester.pumpWidget(
        ChangeNotifierProvider<ChatProvider>.value(
          value: provider,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showChatSheet(context, voiceInput: voice),
                    child: const Text('Open chat'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open chat'));
      await tester.pumpAndSettle();
      return voice;
    }

    String boxText(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    testWidgets('speaking fills the box; the user still taps send', (tester) async {
      final voice = await openWithVoice(tester);
      await tester.tap(find.byKey(const Key('voice-mic')));
      await tester.pump();
      expect(voice.starts, 1);
      expect(voice.urdu, isFalse);
      expect(find.byKey(const Key('voice-status')), findsOneWidget); // "Listening…"

      voice.say('lunch mein 2 roti', done: false);
      await tester.pump();
      expect(boxText(tester), 'lunch mein 2 roti');
      voice.say('lunch mein 2 roti aur daal', done: true);
      await tester.pump();
      expect(boxText(tester), 'lunch mein 2 roti aur daal');
      // The last words of a sentence don't switch the mic off.
      expect(find.byKey(const Key('voice-status')), findsOneWidget);
    });

    testWidgets('when the phone stops after a pause, the mic listens again and keeps the words', (
      tester,
    ) async {
      final voice = await openWithVoice(tester);
      await tester.tap(find.byKey(const Key('voice-mic')));
      await tester.pump();
      voice.say('lunch mein biryani', done: true);
      await tester.pump();

      voice.phoneStops(); // Android's silence timeout
      await tester.pump(const Duration(milliseconds: 400));
      expect(voice.starts, 2); // listening again
      expect(find.byKey(const Key('voice-status')), findsOneWidget);

      voice.say('aur raita', done: true);
      await tester.pump();
      expect(boxText(tester), 'lunch mein biryani aur raita');
    });

    testWidgets('after sending, late words from the mic do not come back into the box', (
      tester,
    ) async {
      final voice = await openWithVoice(tester);
      await tester.tap(find.byKey(const Key('voice-mic')));
      await tester.pump();
      voice.say('aaj kaisa raha', done: false);
      await tester.pump();

      await tester.tap(find.byKey(const Key('chat-send')));
      await tester.pump();
      expect(boxText(tester), isEmpty);
      expect(voice.stopped, isTrue);
      expect(find.byKey(const Key('voice-status')), findsNothing);

      voice.say('aaj kaisa raha', done: true); // the phone's late final result
      voice.phoneStops();
      await tester.pump(const Duration(milliseconds: 400));
      expect(boxText(tester), isEmpty);
      expect(voice.starts, 1); // did not start listening again
      await tester.pumpAndSettle();
    });

    testWidgets('a real microphone problem stops the mic with a message', (tester) async {
      final voice = await openWithVoice(tester);
      await tester.tap(find.byKey(const Key('voice-mic')));
      await tester.pump();
      voice.phoneStops(canResume: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(voice.starts, 1);
      expect(find.textContaining('microphone stopped'), findsOneWidget);
    });

    testWidgets('a long silence switches the mic off', (tester) async {
      final voice = await openWithVoice(tester);
      await tester.tap(find.byKey(const Key('voice-mic')));
      await tester.pump();
      for (var i = 0; i < 9; i++) {
        voice.phoneStops();
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(voice.starts, 9); // 1 + 8 restarts, then it gives up
      expect(find.byKey(const Key('voice-status')), findsNothing);
    });

    testWidgets('UR switches the mic to Urdu', (tester) async {
      final voice = await openWithVoice(tester);
      await tester.tap(find.byKey(const Key('voice-language')));
      await tester.pump();
      expect(find.text('UR'), findsOneWidget);
      await tester.tap(find.byKey(const Key('voice-mic')));
      await tester.pump();
      expect(voice.urdu, isTrue);
    });

    testWidgets('no microphone: a clear message, nothing breaks', (tester) async {
      await openWithVoice(tester, available: false);
      await tester.tap(find.byKey(const Key('voice-mic')));
      await tester.pump();
      expect(find.textContaining("microphone isn't available"), findsOneWidget);
    });

    testWidgets('tapping the mic again stops listening', (tester) async {
      final voice = await openWithVoice(tester);
      await tester.tap(find.byKey(const Key('voice-mic')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('voice-mic')));
      await tester.pump();
      expect(voice.stopped, isTrue);
      expect(find.byKey(const Key('voice-status')), findsNothing);
    });
  });

  testWidgets('a question that waits for yes/no shows two buttons; tapping one sends it', (
    tester,
  ) async {
    final sent = <String>[];
    final provider = ChatProvider(
      service: fakeChatService(
        reply: 'Lunch mein yeh add kar doon?\n• 2 pieces Gulab Jamun (90 g), 288 kcal',
        confirm: {'yes': 'Haan, add karo', 'no': 'Nahi'},
        sent: sent,
      ),
      tokenStorage: FakeTokenStorage()..savedToken = 't',
    );
    await tester.pumpWidget(wrap(provider));
    await tester.tap(find.text('Open chat'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'lunch mein 2 gulab jamun add karo');
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Lunch mein yeh add kar doon?'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('chat-confirm-yes')));
    expect(find.byKey(const Key('chat-confirm-yes')), findsOneWidget);
    expect(find.text('Haan, add karo'), findsOneWidget);
    expect(find.text('Nahi'), findsOneWidget);

    await tester.tap(find.byKey(const Key('chat-confirm-yes')));
    await tester.pumpAndSettle();

    expect(sent, ['lunch mein 2 gulab jamun add karo', 'Haan, add karo']);
    // The question has been answered: no buttons left.
    expect(find.byKey(const Key('chat-confirm-yes')), findsNothing);
  });

  testWidgets('asked which meal: a button for each meal and "Nahi"; tapping one sends it', (
    tester,
  ) async {
    final sent = <String>[];
    final provider = ChatProvider(
      service: fakeChatService(
        reply: 'Yeh kis meal mein add karoon?\n• 2 pieces Gulab Jamun (90 g), 288 kcal',
        confirm: {
          'options': ['Breakfast', 'Lunch', 'Dinner', 'Snack'],
          'no': 'Nahi',
        },
        sent: sent,
      ),
      tokenStorage: FakeTokenStorage()..savedToken = 't',
    );
    await tester.pumpWidget(wrap(provider));
    await tester.tap(find.text('Open chat'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '2 gulab jamun log kar do');
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();

    for (final meal in ['Breakfast', 'Lunch', 'Dinner', 'Snack']) {
      expect(find.byKey(Key('chat-option-$meal')), findsOneWidget);
    }
    expect(find.byKey(const Key('chat-confirm-no')), findsOneWidget);
    expect(find.byKey(const Key('chat-confirm-yes')), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('chat-option-Dinner')));
    await tester.tap(find.byKey(const Key('chat-option-Dinner')));
    await tester.pumpAndSettle();

    expect(sent, ['2 gulab jamun log kar do', 'Dinner']);
    expect(find.byKey(const Key('chat-option-Dinner')), findsNothing);
  });

  group('Aura design', () {
    Widget themed(ChatProvider provider, {bool dark = false, bool lessMotion = false}) =>
        ChangeNotifierProvider<ChatProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: ThemeData.light(),
            darkTheme: ThemeData.dark(),
            themeMode: dark ? ThemeMode.dark : ThemeMode.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: lessMotion),
              child: child!,
            ),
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

    ChatProvider slowProvider({Duration delay = const Duration(seconds: 5)}) => ChatProvider(
      service: fakeChatService(reply: 'Aaj theek raha!', delay: delay),
      tokenStorage: FakeTokenStorage()..savedToken = 't',
    );

    testWidgets('while thinking, the line under "Thinking…" changes every two seconds', (
      tester,
    ) async {
      await tester.pumpWidget(themed(slowProvider()));
      await tester.tap(find.text('Open chat'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Aaj kaisa raha?'));
      await tester.pump();
      expect(find.text('Thinking…'), findsOneWidget);
      expect(find.text('Reading your message…'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 2100));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Checking your meals…'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Thinking…'), findsNothing);
      expect(find.text('Aaj theek raha!'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6)); // the history refresh after a reply
    });

    testWidgets('dark mode: the fresh chat and a conversation draw without errors', (tester) async {
      await tester.pumpWidget(themed(slowProvider(delay: Duration.zero), dark: true));
      await tester.tap(find.text('Open chat'));
      await tester.pumpAndSettle();
      expect(find.text("Hi! I'm NutriBot."), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'hello');
      await tester.tap(find.byKey(const Key('chat-send')));
      await tester.pumpAndSettle();
      expect(find.text('Aaj theek raha!'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('with reduced motion nothing keeps moving, even while thinking', (tester) async {
      await tester.pumpWidget(themed(slowProvider(), lessMotion: true));
      await tester.tap(find.text('Open chat'));
      // Settles at once: the resting orb does not turn.
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 2),
      );

      await tester.tap(find.text('Aaj kaisa raha?'));
      // Still thinking (the reply takes 5 s), yet nothing is animating.
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 3),
      );
      expect(find.text('Thinking…'), findsOneWidget);
      expect(find.text('Reading your message…'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(find.text('Aaj theek raha!'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6)); // the history refresh after a reply
    });
  });

  test('confirm JSON: meal options, yes/no, and broken shapes', () {
    final meals = ChatConfirmChoices.fromJson({
      'options': ['Breakfast', 'Lunch'],
      'no': 'No',
    })!;
    expect(meals.options, ['Breakfast', 'Lunch']);
    expect(meals.yes, isNull);
    final yesNo = ChatConfirmChoices.fromJson({'yes': 'Yes, add it', 'no': 'No'})!;
    expect(yesNo.options, isEmpty);
    expect(yesNo.yes, 'Yes, add it');
    expect(ChatConfirmChoices.fromJson({'no': 'No'}), isNull);
    expect(ChatConfirmChoices.fromJson({'options': [], 'yes': 'Y'}), isNull);
  });
}

class _FakeVoice implements VoiceInput {
  _FakeVoice({this.available = true});
  final bool available;
  int starts = 0;
  bool stopped = false;
  bool? urdu;
  void Function(String, bool)? _onText;
  void Function(bool)? _onStopped;

  bool get started => starts > 0;

  void say(String text, {required bool done}) => _onText?.call(text, done);

  /// The phone's recognizer ends on its own (a pause, or an error).
  void phoneStops({bool canResume = true}) => _onStopped?.call(canResume);

  @override
  Future<bool> start({
    required bool urdu,
    required void Function(String text, bool done) onText,
    required void Function(bool canResume) onStopped,
  }) async {
    this.urdu = urdu;
    if (!available) return false;
    starts++;
    _onText = onText;
    _onStopped = onStopped;
    return true;
  }

  @override
  Future<void> stop() async => stopped = true;
}
