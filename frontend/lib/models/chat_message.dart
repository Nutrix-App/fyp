enum ChatSender { user, bot }

class ChatMessage {
  const ChatMessage({required this.text, required this.sender, required this.time});

  final String text;
  final ChatSender sender;
  final String time;
}
