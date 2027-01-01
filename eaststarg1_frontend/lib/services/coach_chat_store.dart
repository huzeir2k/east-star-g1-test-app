import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/chat_message.dart';

/// Today's AI Coach chat, plus the one before it.
///
/// Each day starts a new chat. The previous one can still be read, and its
/// last question and answer can be carried into the new one.
class CoachChat {
  /// The day this chat belongs to, or null before the server has said.
  String? day;
  List<ChatMessage> messages = [];
  List<ChatMessage> previous = [];

  /// Whether the last exchange of [previous] is part of this chat.
  bool continued = false;

  /// Most messages sent with a question. The server ignores any more.
  static const int _maxHistory = 10;

  /// The last question and answer of the previous chat.
  List<ChatMessage> get lastExchange =>
      previous.length < 2 ? const [] : previous.sublist(previous.length - 2);

  /// The earlier messages to send with a new question.
  List<ChatMessage> get history {
    final all = [if (continued) ...lastExchange, ...messages];
    return all.sublist(max(0, all.length - _maxHistory));
  }

  /// Starts a new chat if [today] isn't this chat's day.
  void startDay(String today) {
    if (day != null && day != today && messages.isNotEmpty) {
      previous = messages;
      messages = [];
      continued = false;
    }
    day = today;
  }
}

/// Keeps the chat and the student's random ID on this device.
class CoachChatStore {
  static const String chatKey = 'ai_coach_chat_v1';
  static const String idKey = 'ai_coach_student_id';

  final SharedPreferences _prefs;

  CoachChatStore._(this._prefs);

  static Future<CoachChatStore> open() async =>
      CoachChatStore._(await SharedPreferences.getInstance());

  /// A random ID the server counts questions against. It says nothing about
  /// the student or the phone.
  Future<String> studentId() async {
    final saved = _prefs.getString(idKey);
    if (saved != null) return saved;
    final random = Random.secure();
    final id = [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    await _prefs.setString(idKey, id);
    return id;
  }

  CoachChat load() {
    try {
      final saved = _prefs.getString(chatKey);
      if (saved == null) return CoachChat();
      final json = jsonDecode(saved) as Map<String, dynamic>;
      List<ChatMessage> messages(String key) => [
            for (final m in json[key] as List<dynamic>)
              ChatMessage.fromJson(m as Map<String, dynamic>),
          ];
      return CoachChat()
        ..day = json['day'] as String?
        ..messages = messages('messages')
        ..previous = messages('previous')
        ..continued = json['continued'] as bool;
    } catch (e) {
      debugPrint('Ignoring an unreadable chat: $e');
      return CoachChat();
    }
  }

  Future<void> save(CoachChat chat) async {
    try {
      await _prefs.setString(
        chatKey,
        jsonEncode({
          'day': chat.day,
          'messages': chat.messages,
          'previous': chat.previous,
          'continued': chat.continued,
        }),
      );
    } catch (e) {
      // Losing a save shouldn't interrupt the chat.
      debugPrint('Could not save the chat: $e');
    }
  }
}
