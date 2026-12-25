import 'dart:math';

import 'package:flutter/material.dart';

import '../models/chat_message.dart';
import '../services/ai_coach_service.dart';
import '../theme.dart';
import 'widgets.dart';

/// A chat-style screen where students can ask the AI Coach questions
/// about the rules of the road in any language, or ask to be quizzed.
class AiCoachScreen extends StatefulWidget {
  const AiCoachScreen({super.key});

  @override
  State<AiCoachScreen> createState() => _AiCoachScreenState();
}

class _AiCoachScreenState extends State<AiCoachScreen> {
  final AiCoachService _service = AiCoachService();
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<ChatMessage> _messages = [
    ChatMessage(
      isUser: false,
      text: 'Hi! I\'m your AI Coach. Ask me anything about the '
          'G1 test \u2014 road signs, right-of-way, speed limits, and '
          'more \u2014 in any language you like. You can also ask me to '
          'quiz you!',
    ),
  ];

  /// The message being sent, or the one that failed. It only joins
  /// [_messages] once answered, so the history never has an unanswered turn.
  String? _pending;
  bool _isSending = false;
  String? _error;

  @override
  void dispose() {
    _service.close();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _sendInput() {
    final text = _inputController.text.trim();
    if (text.isEmpty || _isSending) return;
    _inputController.clear();
    _send(text);
  }

  Future<void> _send(String text) async {
    // Skip the on-screen greeting (index 0): it isn't a real model turn, so
    // the API conversation should start with a user turn.
    final history = _messages.sublist(1);

    setState(() {
      _pending = text;
      _isSending = true;
      _error = null;
    });
    _scrollToBottom();

    try {
      final answer = await _service.ask(text, history);
      if (!mounted) return;
      setState(() {
        _messages
          ..add(ChatMessage(text: text, isUser: true))
          ..add(ChatMessage(text: answer, isUser: false));
        _pending = null;
      });
    } on AiCoachException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final pending = _pending;
    final error = _error;

    return Scaffold(
      appBar: AppBar(title: const Text('AI Coach')),
      body: SafeArea(
        child: CenteredContent(
          maxWidth: 760,
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16.0),
                  children: [
                    for (final message in _messages)
                      _ChatBubble(message: message),
                    if (pending != null)
                      _ChatBubble(
                        message: ChatMessage(text: pending, isUser: true),
                      ),
                    if (_isSending)
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 8.0),
                          child: SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (error != null && pending != null)
                Container(
                  width: double.infinity,
                  color: AppColors.redSoft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12.0,
                    vertical: 4.0,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          error,
                          style: const TextStyle(color: AppColors.red),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _send(pending),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _inputController,
                          decoration: const InputDecoration(
                            hintText: 'Ask a question, in any language...',
                            border: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.all(Radius.circular(12)),
                            ),
                            filled: true,
                            fillColor: Colors.white,
                            counterText: '',
                          ),
                          maxLength: 1000,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _sendInput(),
                        ),
                      ),
                      const SizedBox(width: 8.0),
                      IconButton.filled(
                        onPressed: _isSending ? null : _sendInput,
                        icon: const Icon(Icons.send),
                        tooltip: 'Send',
                        style: IconButton.styleFrom(
                          minimumSize: const Size(52, 52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final ChatMessage message;

  const _ChatBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final alignment =
        message.isUser ? Alignment.centerRight : Alignment.centerLeft;
    final color = message.isUser ? AppColors.green : Colors.white;
    final textColor = message.isUser ? Colors.white : AppColors.ink;

    return Align(
      alignment: alignment,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4.0),
        padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 10.0),
        constraints: BoxConstraints(
          maxWidth: min(MediaQuery.sizeOf(context).width * 0.8, 560),
        ),
        decoration: BoxDecoration(
          color: color,
          border: message.isUser ? null : Border.all(color: AppColors.line),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          message.text,
          style:
              Theme.of(context).textTheme.bodyLarge?.copyWith(color: textColor),
        ),
      ),
    );
  }
}
