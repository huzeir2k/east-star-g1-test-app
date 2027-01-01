import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eaststarg1_frontend/models/coach_usage.dart';
import 'package:eaststarg1_frontend/services/ai_coach_service.dart';
import 'package:eaststarg1_frontend/theme.dart';
import 'package:eaststarg1_frontend/views/ai_coach_screen.dart';

/// Stands in for the server, with its own day and count.
class _FakeServer {
  String day = '2026-12-25';
  int remaining = 15;
  int opensInSeconds = 12000;
  String? closedBy;
  bool offline = false;
  final List<Map<String, dynamic>> asked = [];
  final Set<String?> ids = {};

  Map<String, dynamic> get usage => {
        'limit': 15,
        'remaining': remaining,
        'day': day,
        'opensInSeconds': opensInSeconds,
        'closedBy': closedBy ?? (remaining == 0 ? 'student' : null),
      };

  Future<http.Response> handle(http.Request request) async {
    if (offline) throw http.ClientException('offline');
    ids.add(request.headers['X-Student-Id']);
    if (request.url.path == '/usage') {
      return http.Response(jsonEncode({'usage': usage}), 200);
    }
    if (usage['closedBy'] != null) {
      return http.Response(jsonEncode({'error': 'x', 'usage': usage}), 429);
    }
    remaining--;
    asked.add(jsonDecode(request.body) as Map<String, dynamic>);
    return http.Response(
      jsonEncode({'answer': 'Answer ${asked.length}', 'usage': usage}),
      200,
    );
  }
}

void main() {
  late _FakeServer server;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = _FakeServer();
  });

  Future<void> openCoach(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox()); // Close any open one.
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: AiCoachScreen(
        service: AiCoachService(
          baseUrl: 'http://coach',
          client: MockClient(server.handle),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> ask(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
  }

  testWidgets('counts down, then closes and says when it opens',
      (tester) async {
    server.remaining = 2;
    await openCoach(tester);
    expect(find.text('2 of 15 questions left today'), findsOneWidget);
    await ask(tester, 'First');
    expect(find.text('1 of 15 questions left today'), findsOneWidget);
    await ask(tester, 'Second');

    expect(find.byType(TextField), findsNothing);
    expect(find.text("You've used all 15 questions today"), findsOneWidget);
    expect(find.textContaining('in about 3 h 20 min'), findsOneWidget);
    await tester.pump(const Duration(minutes: 5));
    expect(find.textContaining('in about 3 h 15 min'), findsOneWidget);
  });

  testWidgets('opens by itself, with a new chat that can be continued',
      (tester) async {
    server
      ..remaining = 3
      ..opensInSeconds = 40;
    await openCoach(tester);
    await ask(tester, 'Long question ' * 30);
    await ask(tester, 'Long question ' * 30);
    await ask(tester, 'Old question');
    expect(find.byType(TextField), findsNothing);

    server
      ..day = '2026-12-26'
      ..remaining = 15
      ..opensInSeconds = 86400;
    await tester.pump(const Duration(seconds: 41));
    await tester.pumpAndSettle();
    expect(find.text('15 of 15 questions left today'), findsOneWidget);
    expect(find.text('New chat'), findsOneWidget);

    // The button is in view without scrolling.
    await tester.tap(find.text('Continue from my last question'));
    await tester.pumpAndSettle();
    expect(find.text('Continuing from: "Old question"'), findsOneWidget);
    await ask(tester, 'And then?');
    expect(
      [for (final turn in server.asked.last['history'] as List) turn['text']],
      ['Old question', 'Answer 3'],
    );
  });

  testWidgets('a new day forgets the old chat unless it is continued',
      (tester) async {
    await openCoach(tester);
    await ask(tester, 'Old question');
    server.day = '2026-12-26';
    await openCoach(tester);
    await ask(tester, 'New question');
    expect(server.asked.last['history'], isEmpty);
    expect(find.text('Continue from my last question'), findsNothing);
  });

  testWidgets('reopening on the same day keeps the chat and the ID',
      (tester) async {
    await openCoach(tester);
    await ask(tester, 'Hello');
    await openCoach(tester);
    expect(find.text('Hello'), findsOneWidget);
    expect(find.text('Your last chat'), findsNothing);
    expect(server.ids.single, hasLength(32));
  });

  testWidgets('a question refused by the limit is kept', (tester) async {
    await openCoach(tester);
    server.closedBy = 'everyone';
    await ask(tester, 'Too late');
    expect(find.text('The AI Coach has reached its limit for today'),
        findsOneWidget);
    server
      ..closedBy = null
      ..opensInSeconds = 60;
    await tester.pump(const Duration(seconds: 12000));
    await tester.pumpAndSettle();
    expect(find.text('Too late'), findsOneWidget);
  });

  testWidgets('works without a count when the server is offline',
      (tester) async {
    server.offline = true;
    await openCoach(tester);
    expect(find.textContaining('questions left'), findsNothing);
    await ask(tester, 'Hello');
    expect(find.text('Retry'), findsOneWidget);
    server.offline = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('14 of 15 questions left today'), findsOneWidget);
  });

  test('waiting time is easy to read', () {
    expect(formatWait(const Duration(hours: 3, minutes: 20)), '3 h 20 min');
    expect(formatWait(const Duration(hours: 2)), '2 h');
    expect(formatWait(const Duration(minutes: 59, seconds: 1)), '1 h');
    expect(formatWait(const Duration(seconds: -5)), '1 min');
  });
}
