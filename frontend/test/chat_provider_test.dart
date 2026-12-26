import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/models/chat.dart';
import 'package:nutrix/providers/chat_provider.dart';
import 'package:nutrix/services/chat_service.dart';

import 'support/fake_chat_service.dart';
import 'support/fake_token_storage.dart';
import 'package:nutrix/navigation/route_names.dart';

void main() {
  ChatProvider makeProvider({
    String reply = 'Bot says hi.',
    List<Map<String, dynamic>> conversations = const [],
    Map<String, Map<String, dynamic>> conversationDetails = const {},
    FakeTokenStorage? tokenStorage,
  }) => ChatProvider(
    service: fakeChatService(
      reply: reply,
      conversations: conversations,
      conversationDetails: conversationDetails,
    ),
    tokenStorage: tokenStorage ?? (FakeTokenStorage()..savedToken = 'test-token'),
  );

  test('starts with a single greeting bot message', () {
    final provider = makeProvider();
    expect(provider.messages, hasLength(1));
    expect(provider.messages.single.role, ChatRole.bot);
  });

  group('overlay open/close', () {
    test('setOverlayOpen toggles overlayOpen and notifies', () {
      final provider = makeProvider();
      var notifications = 0;
      provider.addListener(() => notifications++);

      provider.setOverlayOpen(true);
      expect(provider.overlayOpen, isTrue);
      expect(notifications, 1);

      provider.setOverlayOpen(false);
      expect(provider.overlayOpen, isFalse);
      expect(notifications, 2);
    });

    test('setting the same value again does not notify', () {
      final provider = makeProvider();
      provider.setOverlayOpen(true);
      var notifications = 0;
      provider.addListener(() => notifications++);
      provider.setOverlayOpen(true);
      expect(notifications, 0);
    });
  });

  group('sendMessage', () {
    test('appends the user message, then the bot reply, and stores the conversationId', () async {
      final provider = makeProvider(reply: 'Aaj kaafi acha raha!');

      final future = provider.sendMessage('Aaj kaisa raha?');
      // Right after calling, the user turn is already appended and sending.
      expect(provider.messages.last.role, ChatRole.user);
      expect(provider.isSending, isTrue);

      await future;

      expect(provider.isSending, isFalse);
      expect(provider.messages.last.role, ChatRole.bot);
      expect(provider.messages.last.text, 'Aaj kaafi acha raha!');
      expect(provider.conversationId, isNotNull);
      expect(provider.sendError, isNull);
    });

    test('a second message reuses the same conversationId', () async {
      final provider = makeProvider();
      await provider.sendMessage('first');
      final firstId = provider.conversationId;
      await provider.sendMessage('second');
      expect(provider.conversationId, firstId);
    });

    test('blank input is a no-op', () async {
      final provider = makeProvider();
      final before = provider.messages.length;
      await provider.sendMessage('   ');
      expect(provider.messages.length, before);
    });

    test('a missing token surfaces as sendError, keeping the user message visible', () async {
      final provider = makeProvider(tokenStorage: FakeTokenStorage());
      await provider.sendMessage('hello');

      expect(provider.sendError, 'Please log in again.');
      expect(provider.messages.last.role, ChatRole.user); // no bot reply appended
      expect(provider.isSending, isFalse);
    });

    test('a backend failure surfaces as sendError', () async {
      final provider = ChatProvider(
        service: failingChatService(statusCode: 502, message: "NutriBot couldn't respond."),
        tokenStorage: FakeTokenStorage()..savedToken = 't',
      );
      await provider.sendMessage('hello');
      expect(provider.sendError, "NutriBot couldn't respond.");
    });

    test('retryLastMessage re-sends the trailing user turn after a failure', () async {
      var shouldFail = true;
      final flakyService = ChatService(
        baseUrl: 'http://localhost:5000',
        client: MockClient((request) async {
          if (shouldFail) {
            return http.Response(jsonEncode({'message': "NutriBot couldn't respond."}), 502);
          }
          return http.Response(jsonEncode({'reply': 'recovered', 'conversationId': 'c1'}), 200);
        }),
      );
      final provider = ChatProvider(
        service: flakyService,
        tokenStorage: FakeTokenStorage()..savedToken = 't',
      );

      await provider.sendMessage('please work');
      expect(provider.sendError, isNotNull);

      shouldFail = false;
      await provider.retryLastMessage();

      expect(provider.sendError, isNull);
      expect(provider.messages.last.text, 'recovered');
      // The user turn shouldn't be duplicated.
      expect(provider.messages.where((m) => m.text == 'please work'), hasLength(1));
    });
  });

  group('stopSending (the stop button)', () {
    // A service that holds each reply until the test lets it go, and lists
    // the conversationId each message was sent with.
    ({ChatService service, List<Completer<void>> holds, List<String?> sentIds}) heldService({
      bool mealsLogged = false,
    }) {
      final holds = <Completer<void>>[];
      final sentIds = <String?>[];
      var counter = 0;
      final service = ChatService(
        baseUrl: 'http://localhost:5000',
        client: MockClient((request) async {
          if (request.method != 'POST') {
            return http.Response(jsonEncode({'conversations': []}), 200);
          }
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          counter += 1;
          final n = counter;
          sentIds.add(body['conversationId'] as String?);
          final hold = Completer<void>();
          holds.add(hold);
          await hold.future;
          return http.Response(
            jsonEncode({
              'reply': 'reply to ${body['message']}',
              'conversationId': body['conversationId'] ?? 'conv-$n',
              'mealsLogged': mealsLogged,
            }),
            200,
          );
        }),
      );
      return (service: service, holds: holds, sentIds: sentIds);
    }

    Future<void> settle() => Future<void>.delayed(Duration.zero);

    test('stops waiting at once, keeps the message, and hides the late reply', () async {
      final held = heldService();
      final provider = ChatProvider(service: held.service, tokenStorage: FakeTokenStorage()..savedToken = 't');

      final future = provider.sendMessage('lambi baat');
      await settle();
      expect(provider.isSending, isTrue);

      provider.stopSending();
      expect(provider.isSending, isFalse);
      expect(provider.stopped, isTrue);
      expect(provider.messages.last.text, 'lambi baat');

      held.holds.single.complete();
      await future;

      expect(provider.messages.where((m) => m.text == 'reply to lambi baat'), isEmpty);
      expect(provider.isSending, isFalse);
      expect(provider.sendError, isNull);
    });

    test('a new message can be sent right after stopping, and gets its own reply', () async {
      final held = heldService();
      final provider = ChatProvider(service: held.service, tokenStorage: FakeTokenStorage()..savedToken = 't');

      final first = provider.sendMessage('pehla');
      await settle();
      provider.stopSending();

      final second = provider.sendMessage('doosra');
      await settle();
      expect(provider.isSending, isTrue);
      expect(provider.stopped, isFalse);

      // The stopped reply arriving now must not end the new wait.
      held.holds[0].complete();
      await first;
      expect(provider.isSending, isTrue);

      held.holds[1].complete();
      await second;
      expect(provider.isSending, isFalse);
      expect(provider.messages.last.text, 'reply to doosra');
      expect(provider.messages.where((m) => m.text == 'reply to pehla'), isEmpty);
    });

    test('a stopped first message still gives the chat its id, so the next goes to the same thread', () async {
      final held = heldService();
      final provider = ChatProvider(service: held.service, tokenStorage: FakeTokenStorage()..savedToken = 't');

      final first = provider.sendMessage('pehla');
      await settle();
      provider.stopSending();
      held.holds[0].complete();
      await first;
      expect(provider.conversationId, 'conv-1');

      final second = provider.sendMessage('doosra');
      await settle();
      expect(held.sentIds[1], 'conv-1');
      held.holds[1].complete();
      await second;
    });

    test('if the stopped message saved a meal, Home and History still refresh', () async {
      final held = heldService(mealsLogged: true);
      final provider = ChatProvider(service: held.service, tokenStorage: FakeTokenStorage()..savedToken = 't');
      final before = mealsChanged.value;

      final future = provider.sendMessage('haan');
      await settle();
      provider.stopSending();
      held.holds.single.complete();
      await future;

      expect(mealsChanged.value, before + 1);
    });

    test('a reply that arrives after New Chat does not land in the new chat', () async {
      final held = heldService();
      final provider = ChatProvider(service: held.service, tokenStorage: FakeTokenStorage()..savedToken = 't');

      final future = provider.sendMessage('purani baat');
      await settle();
      provider.startNewChat();
      held.holds.single.complete();
      await future;

      expect(provider.messages, hasLength(1)); // just the greeting
      expect(provider.conversationId, isNull);
      expect(provider.isSending, isFalse);
    });

    test('does nothing when no reply is awaited', () {
      final provider = makeProvider();
      provider.stopSending();
      expect(provider.stopped, isFalse);
    });
  });

  group('startNewChat', () {
    test('resets to a fresh greeting and clears the conversationId/error', () async {
      final provider = makeProvider();
      await provider.sendMessage('hi');
      expect(provider.messages.length, greaterThan(1));

      provider.startNewChat();

      expect(provider.messages, hasLength(1));
      expect(provider.messages.single.role, ChatRole.bot);
      expect(provider.conversationId, isNull);
      expect(provider.sendError, isNull);
    });
  });

  group('loadHistory', () {
    test('populates the history list', () async {
      final provider = makeProvider(
        conversations: [
          {
            'id': 'c1',
            'title': 'Weekly check-in',
            'lastMessagePreview': 'Protein thoda kam hai.',
            'messageCount': 4,
            'updatedAt': '2026-09-10T10:00:00.000Z',
          },
        ],
      );

      expect(provider.isLoadingHistory, isFalse);
      final future = provider.loadHistory();
      expect(provider.isLoadingHistory, isTrue);
      await future;

      expect(provider.isLoadingHistory, isFalse);
      expect(provider.history, hasLength(1));
      expect(provider.history.single.title, 'Weekly check-in');
      expect(provider.historyError, isNull);
    });

    test('a missing token surfaces as historyError', () async {
      final provider = makeProvider(tokenStorage: FakeTokenStorage());
      await provider.loadHistory();
      expect(provider.historyError, isNotNull);
      expect(provider.history, isEmpty);
    });
  });

  group('openConversation', () {
    test('replaces the current messages with the loaded conversation', () async {
      final provider = makeProvider(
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

      final future = provider.openConversation('c1');
      expect(provider.isLoadingConversation, isTrue);
      await future;

      expect(provider.isLoadingConversation, isFalse);
      expect(provider.conversationId, 'c1');
      expect(provider.messages, hasLength(2));
      expect(provider.messages.first.text, 'How was my week?');
      expect(provider.messages.last.role, ChatRole.bot);
    });

    test('a conversation-switch failure surfaces as sendError', () async {
      final provider = makeProvider(); // no matching id -> 404
      await provider.openConversation('missing');
      expect(provider.sendError, isNotNull);
    });
  });

  group('reset', () {
    test('wipes messages/history/conversationId back to a fresh greeting', () async {
      final provider = makeProvider(
        conversations: [
          {'id': 'c1', 'title': 'x', 'lastMessagePreview': 'y', 'messageCount': 1, 'updatedAt': null},
        ],
      );
      await provider.sendMessage('hi');
      await provider.loadHistory();
      provider.setOverlayOpen(true);

      provider.reset();

      expect(provider.messages, hasLength(1));
      expect(provider.conversationId, isNull);
      expect(provider.history, isEmpty);
      expect(provider.overlayOpen, isFalse);
    });
  });

  test('a meal saved by NutriBot tells Home and History to refresh', () async {
    final before = mealsChanged.value;
    for (final logged in [false, true]) {
      final provider = ChatProvider(
        service: ChatService(
          baseUrl: 'http://localhost:5000',
          client: MockClient(
            (request) async => http.Response(
              request.method == 'POST'
                  ? '{"reply":"Done!","conversationId":"c1","mealsLogged":$logged}'
                  : '{"conversations":[]}',
              200,
            ),
          ),
        ),
        tokenStorage: FakeTokenStorage()..savedToken = 't',
      );
      await provider.sendMessage('haan');
    }
    expect(mealsChanged.value, before + 1);
  });

  test('today\'s workout goes with each message', () async {
    String? sentBody;
    final provider = ChatProvider(
      service: ChatService(
        baseUrl: 'http://localhost:5000',
        client: MockClient((request) async {
          if (request.method == 'POST') sentBody = request.body;
          return http.Response('{"reply":"ok","conversationId":"c1","conversations":[]}', 200);
        }),
      ),
      tokenStorage: FakeTokenStorage()..savedToken = 't',
      workoutContext: () => {'day': 3, 'exercises': ['Step Touch']},
    );
    await provider.sendMessage('aaj kaunsi exercise karni hai?');
    expect(sentBody, contains('"workout":{"day":3,"exercises":["Step Touch"]}'));
  });
}

