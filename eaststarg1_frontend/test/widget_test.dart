import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eaststarg1_frontend/main.dart';
import 'package:eaststarg1_frontend/models/quiz_attempt.dart';
import 'package:eaststarg1_frontend/models/quiz_model.dart';
import 'package:eaststarg1_frontend/services/progress_service.dart';
import 'package:eaststarg1_frontend/views/quiz_screen.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('App opens on the home screen', (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(MyApp());
      // Give the question data time to load.
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await tester.pump();

    expect(find.text('Mock G1 Test'), findsOneWidget);
    expect(find.text('Road Signs'), findsOneWidget);
    expect(find.text('Weak questions'), findsNothing);
    expect(find.textContaining('Not affiliated with'), findsOneWidget);
  });

  testWidgets('A mistake can be reviewed, and a retake starts empty',
      (tester) async {
    final progress = await ProgressService.load();
    const question = QuizQuestion(
      id: 1,
      section: QuizSection.rules,
      question: 'Pick one',
      options: ['right', 'wrong'],
      correctOption: 0,
      explanation: 'Because it is right.',
    );
    await tester.pumpWidget(MaterialApp(
      home: QuizScreen(
        title: 'Rules',
        kind: QuizKind.category,
        progress: progress,
        buildQuestions: () => [question],
      ),
    ));

    await tester.tap(find.text('wrong'));
    await tester.pump();
    await tester.tap(find.text('Check answer'));
    await tester.pump();
    expect(find.text('Not quite'), findsOneWidget);
    expect(find.text('Because it is right.'), findsOneWidget);

    await tester.tap(find.text('See results'));
    await tester.pumpAndSettle();

    expect(find.text('out of 1'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Your answer')), findsOneWidget);
    expect(find.text('wrong'), findsOneWidget);
    expect(find.text('right'), findsOneWidget);
    expect(find.text('Because it is right.'), findsOneWidget);
    expect(progress.missedIds, {1});

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    // Nothing is selected, so there is nothing to check yet.
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });
}
