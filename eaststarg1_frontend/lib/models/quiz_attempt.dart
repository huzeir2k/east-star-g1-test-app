import 'dart:math';

import 'quiz_model.dart';

/// What kind of quiz is being taken. Decides how it is marked and saved.
enum QuizKind { category, mockTest, weakQuestions }

/// Questions in each section of the G1 knowledge test.
const int mockQuestionsPerSection = 20;

/// Correct answers needed in each section to pass.
const int mockPassMark = 16;

/// Picks a random mock test: signs first, then rules.
List<QuizQuestion> buildMockTest(
  List<QuizCategory> categories,
  Random random,
) {
  return [
    for (final section in QuizSection.values)
      ...([
        for (final category in categories)
          if (category.section == section) ...category.questions,
      ]..shuffle(random))
          .take(mockQuestionsPerSection),
  ];
}

/// Correct answers out of the questions asked.
class QuizScore {
  final int correct;
  final int total;

  const QuizScore(this.correct, this.total);

  double get ratio => total == 0 ? 0 : correct / total;

  @override
  String toString() => '$correct / $total';
}

/// A finished quiz: the questions as shown, and the option picked for each.
class QuizAttempt {
  final QuizKind kind;
  final List<QuizQuestion> questions;
  final List<int> answers;

  QuizAttempt({
    required this.kind,
    required this.questions,
    required this.answers,
  }) : assert(questions.length == answers.length);

  bool isCorrect(int index) =>
      answers[index] == questions[index].correctOption;

  QuizScore get score => _scoreWhere((_) => true);

  QuizScore sectionScore(QuizSection section) =>
      _scoreWhere((q) => q.section == section);

  /// Positions of the questions answered incorrectly.
  List<int> get missed => [
        for (var i = 0; i < questions.length; i++)
          if (!isCorrect(i)) i,
      ];

  /// A mock test must be passed in both sections; anything else needs 80%.
  bool get passed => kind == QuizKind.mockTest
      ? QuizSection.values.every((s) => sectionScore(s).correct >= mockPassMark)
      : score.ratio >= 0.8;

  QuizScore _scoreWhere(bool Function(QuizQuestion) test) {
    var correct = 0;
    var total = 0;
    for (var i = 0; i < questions.length; i++) {
      if (!test(questions[i])) continue;
      total++;
      if (isCorrect(i)) correct++;
    }
    return QuizScore(correct, total);
  }
}
