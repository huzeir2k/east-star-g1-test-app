import 'dart:convert';

import 'package:ai_coach_backend/gemini_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const _key = 'secret-key';

GeminiClient _client(MockClientHandler handler) => GeminiClient(
  _key,
  retryDelay: Duration.zero,
  httpClient: MockClient(handler),
);

http.Response _json(Object body) => http.Response(jsonEncode(body), 200);

Future<String> _reply(GeminiClient client) => client.generateReply(
  systemInstruction: 'Be helpful.',
  history: [],
  finalUserMessage: 'Hi',
);

void main() {
  test('sends the key in a header, not the URL', () async {
    late http.Request sent;
    final client = _client((request) async {
      sent = request;
      return _json({
        'embedding': {
          'values': [1, 0.5],
        },
      });
    });

    expect(await client.embedText('hi', taskType: 'RETRIEVAL_QUERY'), [1, 0.5]);
    expect(sent.headers['x-goog-api-key'], _key);
    expect(sent.url.toString(), isNot(contains(_key)));
  });

  test('retries temporary failures', () async {
    var calls = 0;
    final client = _client((request) async {
      calls++;
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['generationConfig'], {
        'thinkingConfig': {'thinkingLevel': 'low'},
        'maxOutputTokens': maxReplyTokens,
      });
      if (calls == 1) return http.Response('slow down', 429);
      if (calls == 2) return http.Response('oops', 503);
      return _json({
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'Hello'},
              ],
            },
          },
        ],
      });
    });

    expect(await _reply(client), 'Hello');
    expect(calls, 3);
  });

  test('gives up after maxAttempts', () async {
    var calls = 0;
    final client = _client((_) async {
      calls++;
      return http.Response('slow down', 429);
    });

    await expectLater(
      _reply(client),
      throwsA(
        isA<GeminiException>().having(
          (e) => e.isTemporary,
          'isTemporary',
          isTrue,
        ),
      ),
    );
    expect(calls, 3);
  });

  test('can stop at the usage limit without retrying', () async {
    var calls = 0;
    final client = GeminiClient(
      _key,
      retryDelay: Duration.zero,
      retryWhenLimited: false,
      httpClient: MockClient((_) async {
        calls++;
        return http.Response('slow down', 429);
      }),
    );

    await expectLater(_reply(client), throwsA(isA<GeminiException>()));
    expect(calls, 1);
  });

  test('does not retry a rejected request', () async {
    var calls = 0;
    final client = _client((_) async {
      calls++;
      return http.Response('bad request', 400);
    });

    await expectLater(_reply(client), throwsA(isA<GeminiException>()));
    expect(calls, 1);
  });

  test('connection errors never contain the key', () async {
    final client = _client(
      (request) async => throw http.ClientException('offline', request.url),
    );

    await expectLater(
      _reply(client),
      throwsA(
        isA<GeminiException>().having(
          (e) => e.toString(),
          'text',
          isNot(contains(_key)),
        ),
      ),
    );
  });

  test('a reply without text is an error', () async {
    final client = _client(
      (_) async => _json({
        'candidates': [
          {'finishReason': 'SAFETY'},
        ],
      }),
    );

    await expectLater(_reply(client), throwsA(isA<GeminiException>()));
  });
}
