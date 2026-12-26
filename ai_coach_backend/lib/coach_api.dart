/// The HTTP side of the AI Coach: checks requests, applies the daily limits
/// and turns failures into messages that are safe to show.
library coach_api;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'conversation.dart';
import 'gemini_client.dart';
import 'usage_limiter.dart';

typedef Answer =
    Future<String> Function(String message, List<ChatTurn> history);

/// Largest request accepted. A full history in any language fits.
const int maxBodyBytes = 512 * 1024;

/// Total time allowed per answer. The app waits 60 seconds, so this stays
/// below that.
const _answerTimeout = Duration(seconds: 50);

final _studentId = RegExp(r'^[A-Za-z0-9_-]{16,64}$');

class CoachApi {
  final Answer answer;
  final UsageLimiter limiter;

  /// Whether requests come through a hosting provider's proxy. If so, the
  /// student's address is the last one in X-Forwarded-For. Otherwise that
  /// header could be made up, so it's ignored.
  final bool trustProxy;

  final Duration answerTimeout;

  CoachApi({
    required this.answer,
    required this.limiter,
    this.trustProxy = false,
    this.answerTimeout = _answerTimeout,
  });

  Handler get handler {
    final router = Router()
      ..get('/health', (Request _) => _json(200, {'status': 'ok'}))
      ..get('/usage', _usage)
      ..post('/ask', _ask);
    return const Pipeline()
        .addMiddleware(_corsHeaders())
        .addHandler(router.call);
  }

  Response _usage(Request request) {
    final student = _student(request);
    if (student == null) return _error(400, 'The student ID is missing.');
    return _json(200, {
      'usage': limiter.check(student, _network(request)).toJson(),
    });
  }

  Future<Response> _ask(Request request) async {
    final student = _student(request);
    if (student == null) return _error(400, 'The student ID is missing.');
    final network = _network(request);

    final String? body;
    final String message;
    final List<ChatTurn> history;
    try {
      body = await _readBody(request);
      if (body == null) return _error(413, 'The request is too large.');
      final json = jsonDecode(body) as Map<String, dynamic>;
      message = (json['message'] as String).trim();
      history = trimHistory([
        for (final turn in json['history'] as List<dynamic>? ?? [])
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

    final reservation = limiter.reserve(student, network);
    Map<String, dynamic> usage() => limiter.check(student, network).toJson();
    if (reservation == null) {
      return _json(429, {
        'error': 'No more questions can be answered today.',
        'usage': usage(),
      });
    }

    // Details go to the log only, since they can include internals that
    // students shouldn't see.
    try {
      final reply = await answer(message, history).timeout(answerTimeout);
      return _json(200, {'answer': reply, 'usage': usage()});
    } on TimeoutException {
      // The model may still finish, and charge for, this answer.
      limiter.refund(reservation, spent: true);
      stderr.writeln('Gave up on an answer after $answerTimeout.');
      return _error(504, 'The AI Coach took too long to answer.');
    } on GeminiException catch (e) {
      limiter.refund(reservation, spent: e.mayHaveCost);
      stderr.writeln(e);
      return e.isTemporary
          ? _error(503, 'The AI Coach is busy. Please try again soon.')
          : _error(500, 'The AI Coach could not answer.');
    } catch (e, stackTrace) {
      limiter.refund(reservation, spent: true);
      stderr.writeln('$e\n$stackTrace');
      return _error(500, 'The AI Coach could not answer.');
    }
  }

  static String? _student(Request request) {
    final id = request.headers['x-student-id'] ?? '';
    return _studentId.hasMatch(id) ? id : null;
  }

  String _network(Request request) {
    final forwarded = request.headers['x-forwarded-for'];
    if (trustProxy && forwarded != null) {
      return forwarded.split(',').last.trim();
    }
    final info = request.context['shelf.io.connection_info'];
    return info is HttpConnectionInfo ? info.remoteAddress.address : 'unknown';
  }

  /// Reads the body, or returns null as soon as it proves too large.
  static Future<String?> _readBody(Request request) async {
    if ((request.contentLength ?? 0) > maxBodyBytes) return null;
    final bytes = BytesBuilder(copy: false);
    await for (final part in request.read()) {
      bytes.add(part);
      if (bytes.length > maxBodyBytes) return null;
    }
    return utf8.decode(bytes.takeBytes());
  }
}

Response _error(int status, String message) =>
    _json(status, {'error': message});

Response _json(int status, Map<String, dynamic> body) => Response(
  status,
  body: jsonEncode(body),
  headers: {'Content-Type': 'application/json'},
);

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
  'Access-Control-Allow-Headers': 'Content-Type, X-Student-Id',
};
