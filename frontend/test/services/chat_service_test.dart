import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/models/chat.dart';
import 'package:nutrix/services/auth_service.dart';
import 'package:nutrix/services/chat_service.dart';

void main() {
  ChatService serviceWith(MockClient client) =>
      ChatService(client: client, baseUrl: 'http://localhost:5000');

  group('sendMessage', () {
    test('POSTs the message (and omits conversationId when starting fresh)', () async {
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.toString(), 'http://localhost:5000/api/chat');
        expect(request.headers['Authorization'], 'Bearer jwt-token');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['message'], 'How did today go?');
        expect(body.containsKey('conversationId'), isFalse);

        return http.Response(
          jsonEncode({'reply': 'Aaj theek raha!', 'conversationId': 'conv-1'}),
          200,
        );
      });

      final result = await serviceWith(client).sendMessage(
        token: 'jwt-token',
        message: 'How did today go?',
      );

      expect(result.reply, 'Aaj theek raha!');
      expect(result.conversationId, 'conv-1');
    });

    test('includes conversationId when continuing a thread', () async {
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['conversationId'], 'conv-9');
        return http.Response(jsonEncode({'reply': 'ok', 'conversationId': 'conv-9'}), 200);
      });

      await serviceWith(client).sendMessage(
        token: 't',
        message: 'follow up',
        conversationId: 'conv-9',
      );
    });

    test('throws AuthException with the status code on a non-2xx response', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({'message': "NutriBot couldn't respond right now. Please try again."}),
          502,
        );
      });

      expect(
        () => serviceWith(client).sendMessage(token: 't', message: 'hi'),
        throwsA(
          isA<AuthException>()
              .having((e) => e.statusCode, 'statusCode', 502)
              .having((e) => e.message, 'message', contains("couldn't respond")),
        ),
      );
    });

    test('maps a network failure to a friendly AuthException', () async {
      final client = MockClient((request) async {
        throw http.ClientException('Connection refused');
      });

      expect(
        () => serviceWith(client).sendMessage(token: 't', message: 'hi'),
        throwsA(isA<AuthException>().having((e) => e.statusCode, 'statusCode', isNull)),
      );
    });
  });

  group('listConversations', () {
    test('GETs and parses the conversation summaries', () async {
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.toString(), 'http://localhost:5000/api/chat/conversations');
        return http.Response(
          jsonEncode({
            'conversations': [
              {
                'id': 'c1',
                'title': 'Weekly check-in',
                'lastMessagePreview': 'Aapka protein thoda kam hai.',
                'messageCount': 4,
                'updatedAt': '2026-09-10T10:00:00.000Z',
              },
            ],
          }),
          200,
        );
      });

      final list = await serviceWith(client).listConversations(token: 't');
      expect(list, hasLength(1));
      expect(list.first.id, 'c1');
      expect(list.first.title, 'Weekly check-in');
      expect(list.first.messageCount, 4);
      expect(list.first.updatedAt, isNotNull);
    });

    test('empty list when the account has no conversations', () async {
      final client = MockClient((request) async {
        return http.Response(jsonEncode({'conversations': <dynamic>[]}), 200);
      });
      final list = await serviceWith(client).listConversations(token: 't');
      expect(list, isEmpty);
    });
  });

  group('getConversation', () {
    test('GETs by id and parses the full message list', () async {
      final client = MockClient((request) async {
        expect(request.url.toString(), 'http://localhost:5000/api/chat/conversations/c1');
        return http.Response(
          jsonEncode({
            'conversation': {
              'id': 'c1',
              'title': 'Weekly check-in',
              'messages': [
                {'sender': 'user', 'text': 'How was my week?', 'timestamp': '2026-09-10T09:00:00.000Z'},
                {'sender': 'bot', 'text': 'Overall solid!', 'timestamp': '2026-09-10T09:00:05.000Z'},
              ],
            },
          }),
          200,
        );
      });

      final detail = await serviceWith(client).getConversation(token: 't', id: 'c1');
      expect(detail.messages, hasLength(2));
      expect(detail.messages.first.role, ChatRole.user);
      expect(detail.messages.last.role, ChatRole.bot);
      expect(detail.messages.last.text, 'Overall solid!');
    });

    test('404 surfaces as AuthException', () async {
      final client = MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Conversation not found'}), 404);
      });

      expect(
        () => serviceWith(client).getConversation(token: 't', id: 'missing'),
        throwsA(isA<AuthException>().having((e) => e.statusCode, 'statusCode', 404)),
      );
    });
  });
}
