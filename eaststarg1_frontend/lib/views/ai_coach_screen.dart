import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../models/chat_message.dart';
import '../models/coach_usage.dart';
import '../services/ai_coach_service.dart';
import '../services/coach_chat_store.dart';
import '../theme.dart';
import 'widgets.dart';

/// A chat-style screen where students can ask the AI Coach questions
/// about the rules of the road in any language, or ask to be quizzed.
class AiCoachScreen extends StatefulWidget {
  final AiCoachService? service;

  const AiCoachScreen({super.key, this.service});

  @override
  State<AiCoachScreen> createState() => _AiCoachScreenState();
}

class _AiCoachScreenState extends State<AiCoachScreen> {
  static const Duration _tick = Duration(seconds: 30);

  static final ChatMessage _greeting = ChatMessage(
    isUser: false,
    text: 'Hi! I\'m your AI Coach. Ask me anything about the '
        'G1 test \u2014 road signs, right-of-way, speed limits, and '
        'more \u2014 in any language you like. You can also ask me to '
        'quiz you!',
  );

  late final AiCoachService _service = widget.service ?? AiCoachService();
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late final AppLifecycleListener _lifecycle;
  late final Timer _timer;

  /// Checks again just after questions reset.
  Timer? _resetTimer;

  CoachChatStore? _store;
  String _studentId = '';
  CoachChat _chat = CoachChat();

  /// Null until the server has answered. Students can still ask, and the
  /// server applies the limit.
  CoachUsage? _usage;

  /// Counts down from [CoachUsage.opensIn].
  Duration _opensIn = Duration.zero;

  /// The message being sent, or the one that failed. It only joins the chat
  /// once answered, so the history never has an unanswered turn.
  String? _pending;
  bool _isSending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_tick, (_) => _countDown());
    // Timers can stop while the phone sleeps, so check again afterwards.
    _lifecycle = AppLifecycleListener(onResume: _refreshUsage);
    _open();
  }

  @override
  void dispose() {
    _timer.cancel();
    _resetTimer?.cancel();
    _lifecycle.dispose();
    _service.close();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final store = await CoachChatStore.open();
    final id = await store.studentId();
    if (!mounted) return;
    setState(() {
      _store = store;
      _studentId = id;
      _chat = store.load();
    });
    _scrollToBottom();
    await _refreshUsage();
  }

  Future<void> _refreshUsage() async {
    if (_store == null || _isSending) return;
    final usage = await _service.usage(_studentId);
    // An answer that arrived in the meantime has newer numbers.
    if (!mounted || usage == null || _isSending) return;
    final isNewDay = usage.day != _chat.day;
    setState(() => _applyUsage(usage));
    if (isNewDay) _scrollToBottom();
  }

  void _applyUsage(CoachUsage usage) {
    _usage = usage;
    _opensIn = usage.opensIn;
    _resetTimer?.cancel();
    _resetTimer = Timer(
      usage.opensIn + const Duration(seconds: 1),
      _refreshUsage,
    );
    _chat.startDay(usage.day);
    _store?.save(_chat);
  }

  void _countDown() {
    if (_usage == null) return;
    setState(() => _opensIn -= _tick);
    if (_opensIn <= Duration.zero) _refreshUsage();
  }

  void _continueLastChat() {
    setState(() => _chat.continued = true);
    _store?.save(_chat);
  }

  void _sendInput() {
    final text = _inputController.text.trim();
    if (text.isEmpty || _isSending || _store == null) return;
    _inputController.clear();
    _send(text);
  }

  Future<void> _send(String text) async {
    setState(() {
      _pending = text;
      _isSending = true;
      _error = null;
    });
    _scrollToBottom();

    try {
      final reply =
          await _service.ask(text, _chat.history, studentId: _studentId);
      if (!mounted) return;
      setState(() {
        _applyUsage(reply.usage);
        _chat.messages
          ..add(ChatMessage(text: text, isUser: true))
          ..add(ChatMessage(text: reply.answer, isUser: false));
        _pending = null;
      });
      _store?.save(_chat);
    } on AiCoachLimitException catch (e) {
      if (!mounted) return;
      setState(() {
        _applyUsage(e.usage);
        _pending = null;
        // Keep the unsent question for when the coach opens again.
        _inputController.text = text;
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
    final usage = _usage;
    final lastExchange = _chat.lastExchange;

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
                    if (_chat.previous.isNotEmpty) ...[
                      const _ChatLabel('Your last chat'),
                      for (final message in _chat.previous)
                        Opacity(
                          opacity: 0.65,
                          child: _ChatBubble(message: message),
                        ),
                      const Divider(height: 32),
                      const _ChatLabel('New chat'),
                    ],
                    _ChatBubble(message: _greeting),
                    if (lastExchange.isNotEmpty)
                      if (_chat.continued)
                        _ChatLabel(
                          'Continuing from: "${lastExchange.first.text}"',
                        )
                      else if (_chat.messages.isEmpty &&
                          pending == null &&
                          usage != null &&
                          !usage.isClosed)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton(
                            onPressed: _continueLastChat,
                            child: const Text('Continue from my last question'),
                          ),
                        ),
                    for (final message in _chat.messages)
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
              if (usage != null && usage.isClosed)
                _ClosedNotice(usage: usage, opensIn: _opensIn)
              else ...[
                if (usage != null) _QuestionsLeft(usage: usage),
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
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatLabel extends StatelessWidget {
  final String text;

  const _ChatLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context)
            .textTheme
            .bodyMedium
            ?.copyWith(color: AppColors.muted),
      ),
    );
  }
}

class _QuestionsLeft extends StatelessWidget {
  final CoachUsage usage;

  const _QuestionsLeft({required this.usage});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Text(
        '${usage.remaining} of ${usage.limit} questions left today',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: usage.remaining <= 3 ? AppColors.red : AppColors.muted,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

/// Takes the place of the message box once today's questions are used up.
class _ClosedNotice extends StatelessWidget {
  final CoachUsage usage;
  final Duration opensIn;

  const _ClosedNotice({required this.usage, required this.opensIn});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              switch (usage.closedBy) {
                'student' => "You've used all ${usage.limit} questions today",
                'network' => 'Too many questions from this network today',
                _ => 'The AI Coach has reached its limit for today',
              },
              style: text.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'It opens again at midnight Ontario time, in about '
              '${formatWait(opensIn)}. The practice quizzes and mock test '
              'are still open.',
              style: text.bodyMedium?.copyWith(color: AppColors.muted),
            ),
          ],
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
