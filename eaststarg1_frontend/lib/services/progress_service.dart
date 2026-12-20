import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/quiz_attempt.dart';

/// Best and most recent score for one quiz category.
class CategoryProgress {
  final QuizScore best;
  final QuizScore latest;

  const CategoryProgress({required this.best, required this.latest});
}

/// One finished mock test.
class MockTestRecord {
  final DateTime takenAt;
  final QuizScore score;
  final bool passed;

  const MockTestRecord({
    required this.takenAt,
    required this.score,
    required this.passed,
  });
}

/// Keeps the student's progress on this device.
///
/// Changes apply in memory straight away (and notify listeners), then get
/// written to storage.
class ProgressService extends ChangeNotifier {
  static const String storageKey = 'quiz_progress_v1';
  static const int maxMockTests = 20;

  final SharedPreferences _prefs;
  final Map<String, CategoryProgress> _categories = {};
  final List<MockTestRecord> _mockTests = [];
  final Set<int> _missedIds = {};

  ProgressService._(this._prefs);

  static Future<ProgressService> load() async {
    final service = ProgressService._(await SharedPreferences.getInstance());
    service._restore();
    return service;
  }

  CategoryProgress? category(String name) => _categories[name];

  /// Mock tests taken, oldest first.
  List<MockTestRecord> get mockTests => List.unmodifiable(_mockTests);

  /// Ids of questions last answered incorrectly.
  Set<int> get missedIds => Set.unmodifiable(_missedIds);

  /// Saves a finished quiz. [title] is the category name for category quizzes.
  Future<void> record(QuizAttempt attempt, {required String title}) async {
    for (var i = 0; i < attempt.questions.length; i++) {
      final id = attempt.questions[i].id;
      if (attempt.isCorrect(i)) {
        _missedIds.remove(id);
      } else {
        _missedIds.add(id);
      }
    }

    final score = attempt.score;
    switch (attempt.kind) {
      case QuizKind.category:
        final previous = _categories[title]?.best;
        _categories[title] = CategoryProgress(
          best: previous != null && previous.ratio > score.ratio
              ? previous
              : score,
          latest: score,
        );
      case QuizKind.mockTest:
        _mockTests.add(MockTestRecord(
          takenAt: DateTime.now(),
          score: score,
          passed: attempt.passed,
        ));
        if (_mockTests.length > maxMockTests) _mockTests.removeAt(0);
      case QuizKind.weakQuestions:
        break;
    }

    notifyListeners();
    try {
      await _prefs.setString(storageKey, jsonEncode(_toJson()));
    } catch (e) {
      // Losing a save shouldn't interrupt studying.
      debugPrint('Could not save progress: $e');
    }
  }

  Map<String, dynamic> _toJson() => {
        'categories': {
          for (final entry in _categories.entries)
            entry.key: {
              'best': _scoreToJson(entry.value.best),
              'latest': _scoreToJson(entry.value.latest),
            },
        },
        'mockTests': [
          for (final test in _mockTests)
            {
              'takenAt': test.takenAt.toIso8601String(),
              'score': _scoreToJson(test.score),
              'passed': test.passed,
            },
        ],
        'missedIds': _missedIds.toList(),
      };

  void _restore() {
    try {
      final saved = _prefs.getString(storageKey);
      if (saved == null) return;
      final json = jsonDecode(saved) as Map<String, dynamic>;

      (json['categories'] as Map<String, dynamic>).forEach((name, value) {
        _categories[name] = CategoryProgress(
          best: _scoreFromJson(value['best']),
          latest: _scoreFromJson(value['latest']),
        );
      });
      for (final test in json['mockTests'] as List<dynamic>) {
        _mockTests.add(MockTestRecord(
          takenAt: DateTime.parse(test['takenAt'] as String),
          score: _scoreFromJson(test['score']),
          passed: test['passed'] as bool,
        ));
      }
      _missedIds.addAll((json['missedIds'] as List<dynamic>).cast<int>());
    } catch (e) {
      // Unreadable data is treated as no progress, so the app still opens.
      debugPrint('Ignoring unreadable progress: $e');
      _categories.clear();
      _mockTests.clear();
      _missedIds.clear();
    }
  }

  static List<int> _scoreToJson(QuizScore score) =>
      [score.correct, score.total];

  static QuizScore _scoreFromJson(dynamic json) {
    final values = (json as List<dynamic>).cast<int>();
    return QuizScore(values[0], values[1]);
  }
}
