import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb, kReleaseMode;
import 'package:http/http.dart' as http;

import '../models/chat_message.dart';

/// A failure with a [message] that is safe to show to students.
class AiCoachException implements Exception {
  final String message;

  const AiCoachException(this.message);

  @override
  String toString() => message;
}

/// Talks to the AI Coach backend (see `ai_coach_backend/` at the repo
/// root). The backend holds the Gemini API key and does the
/// retrieval-augmented lookup against the study guide; this service only
/// sends/receives plain chat messages over HTTP.
class AiCoachService {
  /// Set with `--dart-define=AI_COACH_URL=http://192.168.1.23:8080`.
  static const String _configuredUrl = String.fromEnvironment('AI_COACH_URL');

  /// Whether to offer the coach. The fallback address below only works during
  /// development, so a release build needs AI_COACH_URL.
  static const bool isAvailable = _configuredUrl != '' || !kReleaseMode;

  /// Longer than the backend's own 50-second limit, so its error arrives
  /// before we give up.
  static const Duration _timeout = Duration(seconds: 60);

  final String baseUrl;
  final http.Client _client;

  AiCoachService({String? baseUrl, http.Client? client})
      : baseUrl = baseUrl ?? _defaultBaseUrl,
        _client = client ?? http.Client();

  static String get _defaultBaseUrl {
    if (_configuredUrl.isNotEmpty) return _configuredUrl;
    // 10.0.2.2 is the Android emulator's alias for the host machine.
    if (!kIsWeb && Platform.isAndroid) return 'http://10.0.2.2:8080';
    return 'http://localhost:8080';
  }

  Future<String> ask(String message, List<ChatMessage> history) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('$baseUrl/ask'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'message': message,
              'history': [
                for (final m in history)
                  {'role': m.isUser ? 'user' : 'model', 'text': m.text},
              ],
            }),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const AiCoachException(
        'The AI Coach is taking too long to answer. Please try again.',
      );
    } catch (e) {
      debugPrint('AI Coach request to $baseUrl failed: $e');
      throw const AiCoachException(
        "Can't reach the AI Coach. Check your connection and try again.",
      );
    }

    if (response.statusCode != 200) {
      debugPrint('AI Coach returned ${response.statusCode}: ${response.body}');
      throw AiCoachException(switch (response.statusCode) {
        400 => "The AI Coach couldn't read that message. Try a shorter one.",
        503 || 504 => 'The AI Coach is busy right now. '
            'Please wait a minute and try again.',
        _ => 'Something went wrong with the AI Coach. Please try again.',
      });
    }

    try {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final answer = (decoded['answer'] as String).trim();
      if (answer.isNotEmpty) return answer;
    } catch (e) {
      debugPrint('AI Coach sent an unreadable answer: $e');
    }
    throw const AiCoachException(
      "The AI Coach didn't have an answer. Try asking in a different way.",
    );
  }

  void close() => _client.close();
}
