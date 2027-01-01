/// Minimal REST client for the Gemini API, used for both embeddings (to
/// build/query the handbook index) and chat generation (the AI Coach's
/// replies). Uses plain HTTP calls instead of an SDK so there's only one
/// dependency (`http`) to reason about.
library gemini_client;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

const String _baseUrl = 'https://generativelanguage.googleapis.com/v1beta';

const Duration _embedTimeout = Duration(seconds: 10);

/// Writing an answer takes much longer than embedding. Cutting it off early
/// only means starting again from nothing.
const Duration _replyTimeout = Duration(seconds: 40);

/// Chat model used for AI Coach replies unless the server is told otherwise.
const String defaultChatModel = 'gemini-3.5-flash-lite';

/// Longest reply, including the model's thinking. Caps what one can cost.
const int maxReplyTokens = 2048;

/// Embedding model used to index the handbook and embed user questions.
/// Must stay the same model for both steps so vectors are comparable.
const String embeddingModel = 'gemini-embedding-001';

class GeminiException implements Exception {
  final String message;

  /// The HTTP status Gemini returned, or null if it never answered.
  final int? statusCode;

  GeminiException(this.message, {this.statusCode});

  /// Whether this is a temporary problem, so trying again may work.
  bool get isTemporary {
    final status = statusCode;
    return status == null || status == 429 || status >= 500;
  }

  /// Whether Gemini may have charged for the request. It doesn't charge for
  /// ones it answers with an error status.
  bool get mayHaveCost => statusCode == null || statusCode == 200;

  @override
  String toString() => 'GeminiException: $message';
}

/// One turn of a conversation, as sent to/from the Gemini API.
class ChatTurn {
  final String role; // 'user' or 'model'
  final String text;

  ChatTurn({required this.role, required this.text});
}

class GeminiClient {
  final String apiKey;
  final String chatModel;

  /// Tries per request, including the first.
  final int maxAttempts;

  /// Wait before the first retry. Doubles after each one.
  final Duration retryDelay;

  /// Whether to retry after reaching Gemini's usage limit. Retries count
  /// towards the limit too, so with many users they make it worse.
  final bool retryWhenLimited;

  /// Called with a line for the log when a request fails.
  final void Function(String)? onLog;

  final http.Client _http;

  GeminiClient(
    this.apiKey, {
    this.chatModel = defaultChatModel,
    this.maxAttempts = 3,
    this.retryDelay = const Duration(seconds: 1),
    this.retryWhenLimited = true,
    this.onLog,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  /// Posts to the API, retrying temporary failures.
  Future<Map<String, dynamic>> _post(
    String method,
    Map<String, dynamic> body, {
    required Duration timeout,
  }) async {
    var delay = retryDelay;
    for (var attempt = 1; ; attempt++) {
      try {
        return await _postOnce(method, body, timeout);
      } on GeminiException catch (e) {
        onLog?.call('Attempt $attempt of $maxAttempts: ${e.message}');
        final limited = e.statusCode == 429 && !retryWhenLimited;
        if (!e.isTemporary || limited || attempt >= maxAttempts) rethrow;
      }
      await Future<void>.delayed(delay);
      delay *= 2;
    }
  }

  Future<Map<String, dynamic>> _postOnce(
    String method,
    Map<String, dynamic> body,
    Duration timeout,
  ) async {
    final http.Response response;
    try {
      response = await _http
          .post(
            Uri.parse('$_baseUrl/models/$method'),
            headers: {
              'Content-Type': 'application/json',
              // In a header rather than the URL, because URLs end up in
              // error messages and logs.
              'x-goog-api-key': apiKey,
            },
            body: jsonEncode(body),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw GeminiException(
        '$method gave no answer in ${timeout.inSeconds} seconds.',
      );
    } on http.ClientException catch (e) {
      throw GeminiException('$method could not connect: ${e.message}');
    } on IOException catch (e) {
      // TLS failures aren't wrapped in a ClientException.
      throw GeminiException('$method could not connect: $e');
    }

    if (response.statusCode != 200) {
      throw GeminiException(
        '$method failed (${response.statusCode}): ${response.body}',
        statusCode: response.statusCode,
      );
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// Embeds a single piece of text and returns its embedding vector.
  ///
  /// [taskType] should be `RETRIEVAL_DOCUMENT` when embedding handbook
  /// chunks ahead of time, and `RETRIEVAL_QUERY` when embedding a live
  /// user question, so the model optimizes the vectors for matching.
  Future<List<double>> embedText(
    String text, {
    required String taskType,
  }) async {
    final decoded = await _post('$embeddingModel:embedContent', {
      'content': {
        'parts': [
          {'text': text},
        ],
      },
      'taskType': taskType,
    }, timeout: _embedTimeout);
    final values = (decoded['embedding']['values'] as List<dynamic>)
        .map((v) => (v as num).toDouble())
        .toList();
    return values;
  }

  /// Sends a chat turn to Gemini and returns the model's text reply.
  ///
  /// [systemInstruction] sets the AI Coach's persona/rules.
  /// [history] is the prior back-and-forth (oldest first).
  /// [finalUserMessage] is the latest user turn, already augmented with
  /// any retrieved handbook context by the caller.
  Future<String> generateReply({
    required String systemInstruction,
    required List<ChatTurn> history,
    required String finalUserMessage,
  }) async {
    final contents = [
      ...history.map(
        (turn) => {
          'role': turn.role,
          'parts': [
            {'text': turn.text},
          ],
        },
      ),
      {
        'role': 'user',
        'parts': [
          {'text': finalUserMessage},
        ],
      },
    ];

    final decoded = await _post('$chatModel:generateContent', {
      'systemInstruction': {
        'parts': [
          {'text': systemInstruction},
        ],
      },
      'contents': contents,
      // The handbook excerpts carry the facts, so a quick reply matters more
      // than long reasoning.
      'generationConfig': {
        'thinkingConfig': {'thinkingLevel': 'low'},
        'maxOutputTokens': maxReplyTokens,
      },
    }, timeout: _replyTimeout);

    // A blocked or cut-off reply can have no candidates, content or parts.
    final candidates = decoded['candidates'] as List<dynamic>? ?? [];
    var reply = '';
    if (candidates.isNotEmpty) {
      final content = candidates.first['content'] as Map<String, dynamic>?;
      final parts = content?['parts'] as List<dynamic>? ?? [];
      reply = parts.map((p) => p['text'] as String? ?? '').join().trim();
    }
    if (reply.isEmpty) {
      throw GeminiException(
        'Gemini returned no text: ${jsonEncode(decoded)}',
        statusCode: 200,
      );
    }
    return reply;
  }

  void close() => _http.close();
}
