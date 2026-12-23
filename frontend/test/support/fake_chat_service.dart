import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:nutrix/services/chat_service.dart';

/// A [ChatService] good enough for widget/provider tests — POST /api/chat
/// always replies with [reply] and a fresh-or-continued conversationId;
/// GET /conversations and GET /conversations/:id serve [conversations] /
/// [conversationDetails]. For request-shape/parsing coverage, see
/// test/services/chat_service_test.dart.
ChatService fakeChatService({
  String reply = 'Default bot reply.',
  List<Map<String, dynamic>> conversations = const [],
  Map<String, Map<String, dynamic>> conversationDetails = const {},
  Duration delay = Duration.zero,
  Map<String, String>? confirm,
  List<String>? sent,
}) {
  var counter = 0;

  return ChatService(
    baseUrl: 'http://localhost:5000',
    client: MockClient((request) async {
      if (delay > Duration.zero) await Future<void>.delayed(delay);

      if (request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        counter += 1;
        final id = body['conversationId'] as String? ?? 'new-conv-$counter';
        sent?.add(body['message'] as String);
        // A question waiting for yes/no comes with button labels (only for
        // the first message here, so the answer gets a plain reply).
        final withButtons = confirm != null && counter == 1;
        // UTF-8, as the backend sends it (replies can hold "•").
        return http.Response.bytes(
          utf8.encode(jsonEncode({'reply': reply, 'conversationId': id, if (withButtons) 'confirm': confirm})),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }

      if (request.url.path.endsWith('/conversations')) {
        return http.Response(jsonEncode({'conversations': conversations}), 200);
      }

      final id = request.url.pathSegments.last;
      final detail = conversationDetails[id];
      if (detail == null) {
        return http.Response(jsonEncode({'message': 'Conversation not found'}), 404);
      }
      return http.Response(jsonEncode({'conversation': detail}), 200);
    }),
  );
}

/// A [ChatService] whose every call fails with [statusCode]/[message].
ChatService failingChatService({int statusCode = 500, String message = 'Server error'}) {
  return ChatService(
    baseUrl: 'http://localhost:5000',
    client: MockClient((request) async => http.Response(jsonEncode({'message': message}), statusCode)),
  );
}
