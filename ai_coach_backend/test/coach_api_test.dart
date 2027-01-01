import 'dart:async';
import 'dart:convert';

import 'package:ai_coach_backend/coach_api.dart';
import 'package:ai_coach_backend/gemini_client.dart';
import 'package:ai_coach_backend/usage_limiter.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

const _id = 'student-0123456789';

void main() {
  Future<(int, Map<String, dynamic>)> send(
    CoachApi api, {
    String path = 'ask',
    Object? body = const {'message': 'Hi'},
    Map<String, String> headers = const {'X-Student-Id': _id},
  }) async {
    final response = await api.handler(
      Request(
        path == 'ask' ? 'POST' : 'GET',
        Uri.parse('http://localhost/$path'),
        headers: headers,
        body: path == 'ask' ? (body is String ? body : jsonEncode(body)) : null,
      ),
    );
    return (
      response.statusCode,
      jsonDecode(await response.readAsString()) as Map<String, dynamic>,
    );
  }

  CoachApi api(Answer answer, {int perStudent = 15, bool trustProxy = false}) =>
      CoachApi(
        answer: answer,
        limiter: UsageLimiter(perStudent: perStudent, perNetwork: 20),
        trustProxy: trustProxy,
        answerTimeout: const Duration(milliseconds: 50),
      );

  test('counts answers and refuses once the limit is reached', () async {
    var calls = 0;
    final coach = api((_, __) async => 'Answer ${++calls}', perStudent: 2);
    expect((await send(coach, path: 'usage')).$2['usage']['remaining'], 2);
    final (status, body) = await send(coach);
    expect(status, 200);
    expect(body['answer'], 'Answer 1');
    expect(body['usage']['remaining'], 1);
    await send(coach);
    final (refused, limit) = await send(coach);
    expect(refused, 429);
    expect(limit['usage']['closedBy'], 'student');
    expect(limit['usage']['opensInSeconds'], greaterThan(0));
    expect(calls, 2);
  });

  test('questions sent at the same time cannot pass the limit', () async {
    final coach = api((_, __) async {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      return 'ok';
    }, perStudent: 3);
    final results = await Future.wait([
      for (var i = 0; i < 10; i++) send(coach),
    ]);
    expect(results.where((r) => r.$1 == 200).length, 3);
  });

  test('a question without an answer is not counted', () async {
    final failures = <Answer, int>{
      (_, __) async => throw GeminiException('busy', statusCode: 429): 503,
      (_, __) async => throw GeminiException('bad', statusCode: 400): 500,
      (_, __) => Completer<String>().future: 504,
    };
    for (final MapEntry(key: answer, value: expected) in failures.entries) {
      final coach = api(answer);
      expect((await send(coach)).$1, expected);
      expect((await send(coach, path: 'usage')).$2['usage']['remaining'], 15);
    }
  });

  test('rejects bad requests without counting or asking', () async {
    final coach = api((_, __) async => fail('should not ask'));
    expect((await send(coach, headers: {})).$1, 400);
    expect((await send(coach, headers: {'X-Student-Id': 'short'})).$1, 400);
    expect((await send(coach, body: {'message': ' '})).$1, 400);
    expect((await send(coach, body: 'nonsense')).$1, 400);
    expect((await send(coach, body: 'x' * (maxBodyBytes + 1))).$1, 413);
    expect((await send(coach, path: 'usage')).$2['usage']['remaining'], 15);
  });

  test('X-Forwarded-For only counts behind a trusted proxy', () async {
    Future<int> lastStatus(CoachApi coach) async {
      var status = 0;
      for (var i = 0; i < 21; i++) {
        (status, _) = await send(
          coach,
          headers: {
            'X-Student-Id': '$_id-$i',
            'X-Forwarded-For': 'made-up, 10.0.0.$i',
          },
        );
      }
      return status;
    }

    expect(await lastStatus(api((_, __) async => 'ok')), 429);
    expect(await lastStatus(api((_, __) async => 'ok', trustProxy: true)), 200);
  });
}
