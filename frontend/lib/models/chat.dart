/// NutriBot chat models — mirror `backend/models/ChatConversation.js` and
/// the `/api/chat` response shapes.
enum ChatRole { user, bot }

ChatRole chatRoleFromString(String? s) => s == 'user' ? ChatRole.user : ChatRole.bot;

/// The answers NutriBot offers as buttons under a question: yes / no
/// (adding a meal, changing a profile value), or one button per meal when
/// it asks which meal to add the food to ([options], plus [no]).
class ChatConfirmChoices {
  const ChatConfirmChoices({this.yes, required this.no, this.options = const []});

  final String? yes; // e.g. "Haan, add karo"; null when [options] are shown
  final String no; // e.g. "Nahi"
  final List<String> options; // e.g. Breakfast, Lunch, Dinner, Snack

  static ChatConfirmChoices? fromJson(Object? json) {
    if (json is! Map) return null;
    final yes = json['yes'];
    final no = json['no'];
    final rawOptions = json['options'];
    final options = rawOptions is List
        ? rawOptions.whereType<String>().where((o) => o.isNotEmpty).toList()
        : const <String>[];
    if (no is! String || no.isEmpty) return null;
    if (options.isNotEmpty) return ChatConfirmChoices(no: no, options: options);
    if (yes is! String || yes.isEmpty) return null;
    return ChatConfirmChoices(yes: yes, no: no);
  }
}

class ChatMessageModel {
  const ChatMessageModel({required this.role, required this.text, this.timestamp, this.confirm});

  final ChatRole role;
  final String text;
  final DateTime? timestamp;

  /// Buttons to show under this bot message (only on the newest reply).
  final ChatConfirmChoices? confirm;

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) => ChatMessageModel(
    role: chatRoleFromString(json['sender'] as String?),
    text: json['text'] as String? ?? '',
    timestamp: DateTime.tryParse(json['timestamp'] as String? ?? ''),
  );
}

/// One row in the "chat history" list.
class ChatConversationSummary {
  const ChatConversationSummary({
    required this.id,
    required this.title,
    required this.lastMessagePreview,
    required this.messageCount,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String lastMessagePreview;
  final int messageCount;
  final DateTime? updatedAt;

  factory ChatConversationSummary.fromJson(Map<String, dynamic> json) => ChatConversationSummary(
    id: json['id']?.toString() ?? '',
    title: json['title'] as String? ?? 'Chat',
    lastMessagePreview: json['lastMessagePreview'] as String? ?? '',
    messageCount: (json['messageCount'] as num?)?.toInt() ?? 0,
    updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
  );
}

/// A full conversation with its messages (GET /api/chat/conversations/:id).
class ChatConversationDetail {
  const ChatConversationDetail({
    required this.id,
    required this.title,
    required this.messages,
  });

  final String id;
  final String title;
  final List<ChatMessageModel> messages;

  factory ChatConversationDetail.fromJson(Map<String, dynamic> json) {
    final msgs = json['messages'] as List<dynamic>? ?? const [];
    return ChatConversationDetail(
      id: json['id']?.toString() ?? '',
      title: json['title'] as String? ?? 'Chat',
      messages: msgs
          .map((m) => ChatMessageModel.fromJson(m as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// POST /api/chat response.
class ChatSendResult {
  const ChatSendResult({required this.reply, required this.conversationId, this.mealsLogged = false, this.confirm});

  /// Set when the reply waits for yes/no: shown as two buttons.
  final ChatConfirmChoices? confirm;

  final String reply;
  final String conversationId;

  /// NutriBot just saved a meal the user confirmed.
  final bool mealsLogged;

  factory ChatSendResult.fromJson(Map<String, dynamic> json) => ChatSendResult(
    reply: json['reply'] as String? ?? '',
    conversationId: json['conversationId']?.toString() ?? '',
    mealsLogged: json['mealsLogged'] == true,
    confirm: ChatConfirmChoices.fromJson(json['confirm']),
  );
}
