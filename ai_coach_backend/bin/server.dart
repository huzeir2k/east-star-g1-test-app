/// Local HTTP server for the AI Coach feature. Exposes a single endpoint,
/// POST /ask, that the Flutter app calls. Keeps the Gemini API key on the
/// server side only -- it is never shipped inside the Flutter app.
///
/// Usage:
///   GEMINI_API_KEY=your_key dart run bin/server.dart
library server;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';

import 'package:ai_coach_backend/conversation.dart';
import 'package:ai_coach_backend/gemini_client.dart';
import 'package:ai_coach_backend/handbook_index.dart';

const _systemInstruction = '''
You are the "East Star AI Coach", a friendly tutor helping students prepare
for Ontario's G1 driver's knowledge test.

Rules:
- Always reply in the same language the student used to ask their question
  (for example Hindi, Punjabi, Malayalam, Arabic, Wolof, Igbo, Yoruba,
  Ukrainian, Turkish, or English). If the language is unclear, ask which
  language they'd prefer.
- Base your answers only on the study guide excerpts provided with each
  question. They come from East Star Driving School's own notes, so never
  describe them as the official handbook or as a government source. If the
  excerpts don't cover the question, say you're not sure rather than
  guessing, and suggest checking the official handbook or asking a
  driving instructor.
- Answer in your own words. Don't recite passages from the official
  handbook, even if asked.
- You may act as a tutor: quiz the student with practice questions when
  asked, give feedback on their answers, and explain mistakes clearly and
  kindly.
- Politely decline requests that are unrelated to driving, road safety, or
  studying for the G1 test.
- Keep answers concise and easy to study from (short paragraphs or bullet
  points), unless the student asks for more detail.
''';

/// Total time allowed per answer. The app waits 60 seconds, so this stays
/// below that.
const _answerTimeout = Duration(seconds: 50);

late HandbookIndex _handbookIndex;
late GeminiClient _gemini;

Future<void> main() async {
  final apiKey = Platform.environment['GEMINI_API_KEY'];
  if (apiKey == null || apiKey.isEmpty) {
    stderr.writeln(
      'Missing GEMINI_API_KEY environment variable.\n'
      'Run like: GEMINI_API_KEY=your_key dart run bin/server.dart',
    );
    exitCode = 1;
    return;
  }

  final indexFile = File('data/handbook_index.json');
  if (!indexFile.existsSync()) {
    stderr.writeln(
      'Could not find data/handbook_index.json.\n'
      'Build it first: GEMINI_API_KEY=your_key dart run bin/build_index.dart',
    );
    exitCode = 1;
    return;
  }

  final indexProblem = _loadIndex(indexFile);
  if (indexProblem != null) {
    stderr.writeln(
      '$indexProblem\n'
      'Run: GEMINI_API_KEY=your_key dart run bin/build_index.dart',
    );
    exitCode = 1;
    return;
  }

  final modelOverride = Platform.environment['GEMINI_CHAT_MODEL'] ?? '';
  _gemini = GeminiClient(
    apiKey,
    chatModel: modelOverride.isEmpty ? defaultChatModel : modelOverride,
    onLog: stderr.writeln,
  );
  stdout.writeln('Loaded ${_handbookIndex.chunks.length} handbook chunks.');

  final router = Router()
    ..get('/health', _healthHandler)
    ..post('/ask', _askHandler);

  final handler = const Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(_corsHeaders())
      .addHandler(router.call);

  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 8080;
  // Only this computer can connect unless HOST says otherwise.
  final hostOverride = Platform.environment['HOST'] ?? '';
  final host = hostOverride.isEmpty ? '127.0.0.1' : hostOverride;
  final server = await shelf_io.serve(handler, host, port);
  stdout.writeln('AI Coach backend listening on http://$host:${server.port}');
}

/// Loads the handbook index, or returns why it can't be used.
String? _loadIndex(File file) {
  final HandbookIndex index;
  try {
    index = HandbookIndex.loadFromFile(file);
  } catch (e) {
    return 'Could not read ${file.path}: $e';
  }
  if (!index.isComplete) return 'The handbook index is only partly built.';
  if (index.embeddingModel != embeddingModel) {
    return 'The handbook index was built with a different embedding model.';
  }
  _handbookIndex = index;
  return null;
}

Response _healthHandler(Request request) =>
    Response.ok(jsonEncode({'status': 'ok'}), headers: _jsonHeaders);

Future<Response> _askHandler(Request request) async {
  final String message;
  final List<ChatTurn> history;
  try {
    final body =
        jsonDecode(await request.readAsString()) as Map<String, dynamic>;
    message = (body['message'] as String).trim();
    history = trimHistory([
      for (final turn in body['history'] as List<dynamic>? ?? [])
        ChatTurn(
          role: turn['role'] == 'user' ? 'user' : 'model',
          text: turn['text'] as String,
        ),
    ]);
  } catch (e) {
    return _error(400, 'The request was not in the expected format.');
  }
  if (message.isEmpty) return _error(400, 'The message is empty.');
  if (message.length > maxMessageLength) {
    return _error(400, 'The message is too long.');
  }

  // Details go to the log only, since they can include internals that
  // students shouldn't see.
  try {
    final answer = await _answer(message, history).timeout(_answerTimeout);
    return Response.ok(jsonEncode({'answer': answer}), headers: _jsonHeaders);
  } on TimeoutException {
    stderr.writeln('Gave up on an answer after $_answerTimeout.');
    return _error(504, 'The AI Coach took too long to answer.');
  } on GeminiException catch (e) {
    stderr.writeln(e);
    return e.isTemporary
        ? _error(503, 'The AI Coach is busy. Please try again soon.')
        : _error(500, 'The AI Coach could not answer.');
  } catch (e, stackTrace) {
    stderr.writeln('$e\n$stackTrace');
    return _error(500, 'The AI Coach could not answer.');
  }
}

Future<String> _answer(String message, List<ChatTurn> history) async {
  final timer = Stopwatch()..start();
  final queryEmbedding = await _gemini.embedText(
    buildSearchQuery(message, history),
    taskType: 'RETRIEVAL_QUERY',
  );
  final matches = _handbookIndex.topMatches(queryEmbedding, topK: 5);
  final context = matches.map((m) => '- ${m.text}').join('\n\n');
  stdout.writeln('Searched the handbook in ${timer.elapsedMilliseconds} ms.');

  timer.reset();
  final reply = await _gemini.generateReply(
    systemInstruction: _systemInstruction,
    history: history,
    finalUserMessage:
        'Student question: $message\n\nRelevant study guide excerpts:\n$context',
  );
  stdout.writeln('Wrote the answer in ${timer.elapsedMilliseconds} ms.');
  return reply;
}

Response _error(int status, String message) => Response(
      status,
      body: jsonEncode({'error': message}),
      headers: _jsonHeaders,
    );

const _jsonHeaders = {'Content-Type': 'application/json'};

/// Allows the Flutter app (running on a different origin/port, e.g. during
/// `flutter run -d chrome`) to call this local server during development.
Middleware _corsHeaders() {
  return (Handler innerHandler) {
    return (Request request) async {
      if (request.method == 'OPTIONS') {
        return Response.ok('', headers: _corsHeadersMap);
      }
      final response = await innerHandler(request);
      return response.change(headers: _corsHeadersMap);
    };
  };
}

const _corsHeadersMap = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type',
};
