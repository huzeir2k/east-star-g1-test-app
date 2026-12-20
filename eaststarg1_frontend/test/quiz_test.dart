import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:eaststarg1_frontend/models/quiz_attempt.dart';
import 'package:eaststarg1_frontend/models/quiz_model.dart';

void main() {
  final json = jsonDecode(File('lib/assets/data.json').readAsStringSync())
      as Map<String, dynamic>;
  final categories = [
    for (final c in json['categories'] as List<dynamic>)
      QuizCategory.fromJson(c as Map<String, dynamic>),
  ];
  final questions = [for (final c in categories) ...c.questions];

  test('question data is valid', () {
    expect(questions.map((q) => q.id).toSet().length, questions.length);
    for (final q in questions) {
      expect(q.correctOption, inInclusiveRange(0, q.options.length - 1));
      expect(q.options.toSet().length, q.options.length, reason: '${q.id}');
      expect(q.explanation, isNotEmpty, reason: '${q.id}');
      final image = q.image;
      if (image != null) {
        expect(File(image).existsSync(), isTrue, reason: image);
      }
    }
  });

  test('shuffling keeps the correct answer', () {
    for (var seed = 0; seed < 20; seed++) {
      for (final q in questions) {
        final shuffled = q.shuffled(Random(seed));
        expect(shuffled.options, unorderedEquals(q.options));
        expect(
          shuffled.options[shuffled.correctOption],
          q.options[q.correctOption],
        );
      }
    }
  });

  test('a mock test has 20 different questions from each section', () {
    final mock = buildMockTest(categories, Random(1));
    expect(mock.map((q) => q.id).toSet().length, 40);
    for (final section in QuizSection.values) {
      expect(mock.where((q) => q.section == section).length, 20);
    }
  });

  test('a mock test must be passed in both sections', () {
    final mock = buildMockTest(categories, Random(1));
    QuizAttempt attempt({required int signsWrong, required int rulesWrong}) {
      final left = {
        QuizSection.signs: signsWrong,
        QuizSection.rules: rulesWrong,
      };
      return QuizAttempt(
        kind: QuizKind.mockTest,
        questions: mock,
        answers: [
          for (final q in mock)
            if (left[q.section]! > 0)
              () {
                left[q.section] = left[q.section]! - 1;
                return (q.correctOption + 1) % q.options.length;
              }()
            else
              q.correctOption,
        ],
      );
    }

    expect(attempt(signsWrong: 4, rulesWrong: 4).passed, isTrue);
    // 35 of 40 overall, but only 15 of 20 on signs.
    expect(attempt(signsWrong: 5, rulesWrong: 0).passed, isFalse);
    expect(attempt(signsWrong: 0, rulesWrong: 5).passed, isFalse);
  });
}
