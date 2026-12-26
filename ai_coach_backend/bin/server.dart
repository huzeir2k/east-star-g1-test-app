/// Local HTTP server for the AI Coach feature. The Flutter app calls
/// POST /ask and GET /usage (see `lib/coach_api.dart`). Keeps the Gemini API key on the
/// server side only -- it is never shipped inside the Flutter app.
///
/// Usage:
///   GEMINI_API_KEY=your_key dart run bin/server.dart
library server;

import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

import 'package:ai_coach_backend/coach_api.dart';
import 'package:ai_coach_backend/conversation.dart';
import 'package:ai_coach_backend/gemini_client.dart';
import 'package:ai_coach_backend/handbook_index.dart';
import 'package:ai_coach_backend/usage_limiter.dart';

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
- Students can only send a few messages a day. When quizzing, put five
  numbered questions in one message, ask for all the answers together, and
  mark them together.
- If it isn't clear what the student means, say so and ask. Never guess
  which rule or situation they mean.
- Politely decline requests that are unrelated to driving, road safety, or
  studying for the G1 test.
- Keep answers concise and easy to study from (short paragraphs or bullet
  points), unless the student asks for more detail.
''';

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
    retryWhenLimited: false,
    onLog: stderr.writeln,
  );
  stdout.writeln('Loaded ${_handbookIndex.chunks.length} handbook chunks.');

  final limiter = UsageLimiter(
    perStudent: _intSetting('DAILY_LIMIT_PER_STUDENT', 15),
    perNetwork: _intSetting('DAILY_LIMIT_PER_NETWORK', 150),
    perDay: _intSetting('DAILY_LIMIT_TOTAL', 500),
    file: File('data/usage.json'),
  );
  final api = CoachApi(
    answer: _answer,
    limiter: limiter,
    trustProxy: Platform.environment['TRUST_PROXY'] == '1',
  );

  final handler = const Pipeline()
      .addMiddleware(logRequests())
      .addHandler(api.handler);

  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 8080;
  // Only this computer can connect unless HOST says otherwise.
  final hostOverride = Platform.environment['HOST'] ?? '';
  final host = hostOverride.isEmpty ? '127.0.0.1' : hostOverride;
  final server = await shelf_io.serve(handler, host, port);
  stdout.writeln('AI Coach backend listening on http://$host:${server.port}');
}

int _intSetting(String name, int fallback) =>
    int.tryParse(Platform.environment[name] ?? '') ?? fallback;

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
