import 'dart:math';

/// The two parts of the G1 knowledge test.
enum QuizSection {
  signs('Road signs'),
  rules('Rules of the road');

  const QuizSection(this.label);

  final String label;
}

/// A category of driving-test questions (e.g. "Road Signs").
class QuizCategory {
  final String name;
  final QuizSection section;

  /// Road sign shown beside the category's name.
  final String? image;
  final List<QuizQuestion> questions;

  QuizCategory({
    required this.name,
    required this.section,
    required this.questions,
    this.image,
  });

  factory QuizCategory.fromJson(Map<String, dynamic> json) {
    final section = QuizSection.values.byName(json['section'] as String);
    return QuizCategory(
      name: json['name'] as String,
      section: section,
      image: json['image'] as String?,
      questions: (json['questions'] as List<dynamic>)
          .map((q) =>
              QuizQuestion.fromJson(q as Map<String, dynamic>, section))
          .toList(),
    );
  }
}

/// A single multiple-choice driving-test question.
class QuizQuestion {
  final int id;
  final QuizSection section;
  final String question;
  final String? image;
  final List<String> options;
  final int correctOption;

  /// Why the correct option is right, shown when reviewing mistakes.
  final String? explanation;

  const QuizQuestion({
    required this.id,
    required this.section,
    required this.question,
    required this.options,
    required this.correctOption,
    this.image,
    this.explanation,
  });

  factory QuizQuestion.fromJson(
    Map<String, dynamic> json,
    QuizSection section,
  ) {
    return QuizQuestion(
      id: json['id'] as int,
      section: section,
      question: json['question'] as String,
      image: json['image'] as String?,
      options: List<String>.from(json['options'] as List<dynamic>),
      correctOption: json['correct_option'] as int,
      explanation: json['explanation'] as String?,
    );
  }

  /// A copy with the options in random order and [correctOption] updated
  /// to match.
  QuizQuestion shuffled(Random random) {
    final order = List<int>.generate(options.length, (i) => i)
      ..shuffle(random);
    return QuizQuestion(
      id: id,
      section: section,
      question: question,
      image: image,
      options: [for (final i in order) options[i]],
      correctOption: order.indexOf(correctOption),
      explanation: explanation,
    );
  }
}
