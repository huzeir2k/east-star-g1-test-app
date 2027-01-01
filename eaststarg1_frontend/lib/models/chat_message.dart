/// A single message in the AI Coach chat transcript.
class ChatMessage {
  final String text;
  final bool isUser;

  ChatMessage({required this.text, required this.isUser});

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        text: json['text'] as String,
        isUser: json['isUser'] as bool,
      );

  Map<String, dynamic> toJson() => {'text': text, 'isUser': isUser};
}
