import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eaststarg1_frontend/models/quiz_attempt.dart';
import 'package:eaststarg1_frontend/models/quiz_model.dart';
import 'package:eaststarg1_frontend/services/progress_service.dart';

/// An attempt at questions 1, 2, ... where `true` is a correct answer.
QuizAttempt _attempt(
  List<bool> results, {
  QuizKind kind = QuizKind.category,
}) {
  return QuizAttempt(
    kind: kind,
    questions: [
      for (var i = 0; i < results.length; i++)
        QuizQuestion(
          id: i + 1,
          section: QuizSection.rules,
          question: 'Question ${i + 1}',
          options: const ['right', 'wrong'],
          correctOption: 0,
        ),
    ],
    answers: [for (final correct in results) correct ? 0 : 1],
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('progress survives a restart', () async {
    final first = await ProgressService.load();
    await first.record(_attempt([true, true]), title: 'Rules');
    await first.record(_attempt([true, false]), title: 'Rules');
    await first.record(
      _attempt([true, false], kind: QuizKind.mockTest),
      title: 'Mock',
    );

    final second = await ProgressService.load();
    expect(second.category('Rules')!.best.correct, 2);
    expect(second.category('Rules')!.latest.correct, 1);
    expect(second.mockTests.single.passed, isFalse);
    expect(second.missedIds, {2});
  });

  test('answering correctly clears a missed question', () async {
    final progress = await ProgressService.load();
    await progress.record(_attempt([false]), title: 'Rules');
    expect(progress.missedIds, {1});
    await progress.record(
      _attempt([true], kind: QuizKind.weakQuestions),
      title: 'Weak',
    );
    expect(progress.missedIds, isEmpty);
    expect(progress.category('Weak'), isNull);
  });

  test('only recent mock tests are kept', () async {
    final progress = await ProgressService.load();
    for (var i = 0; i < ProgressService.maxMockTests + 5; i++) {
      await progress.record(
        _attempt([true], kind: QuizKind.mockTest),
        title: 'Mock',
      );
    }
    expect(progress.mockTests.length, ProgressService.maxMockTests);
  });

  test('unreadable saved data is ignored', () async {
    SharedPreferences.setMockInitialValues({
      ProgressService.storageKey: '{"categories": 5',
    });
    final progress = await ProgressService.load();
    expect(progress.missedIds, isEmpty);
    expect(progress.mockTests, isEmpty);
  });
}
