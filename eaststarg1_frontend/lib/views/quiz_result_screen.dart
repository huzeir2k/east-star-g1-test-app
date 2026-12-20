import 'package:flutter/material.dart';

import '../models/quiz_attempt.dart';
import '../models/quiz_model.dart';
import '../services/progress_service.dart';
import '../theme.dart';
import 'quiz_screen.dart';
import 'widgets.dart';

/// Shows the score, then every missed question with the right answer.
class QuizResultScreen extends StatelessWidget {
  final String title;
  final QuizAttempt attempt;
  final ProgressService progress;
  final List<QuizQuestion> Function() buildQuestions;

  const QuizResultScreen({
    super.key,
    required this.title,
    required this.attempt,
    required this.progress,
    required this.buildQuestions,
  });

  void _tryAgain(BuildContext context) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => QuizScreen(
          title: title,
          kind: attempt.kind,
          progress: progress,
          buildQuestions: buildQuestions,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final missed = attempt.missed;
    // Once every weak question is fixed, there is nothing left to retry.
    final canRetry =
        attempt.kind != QuizKind.weakQuestions || missed.isNotEmpty;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 32, 16, 32),
          child: CenteredContent(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: _ScoreRing(attempt: attempt)),
                const SizedBox(height: 30),
                Text(
                  _headline,
                  textAlign: TextAlign.center,
                  style: text.headlineLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: text.bodyLarge?.copyWith(color: AppColors.muted),
                ),
                if (attempt.kind == QuizKind.mockTest) ...[
                  const SizedBox(height: 24),
                  Panel(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        for (final section in QuizSection.values) ...[
                          _SectionResult(
                            label: section.label,
                            score: attempt.sectionScore(section),
                          ),
                          if (section != QuizSection.values.last)
                            const SizedBox(height: 22),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                Row(
                  children: [
                    if (canRetry) ...[
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _tryAgain(context),
                          child: const Text('Try again'),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.popUntil(
                          context,
                          (route) => route.isFirst,
                        ),
                        child: const Text('Done'),
                      ),
                    ),
                  ],
                ),
                if (missed.isNotEmpty) ...[
                  const SizedBox(height: 36),
                  Text('Review your mistakes', style: text.titleLarge),
                  const SizedBox(height: 12),
                  for (final index in missed) ...[
                    _MistakeCard(
                      question: attempt.questions[index],
                      answer: attempt.answers[index],
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String get _headline {
    if (attempt.missed.isEmpty) return 'Every one right';
    if (attempt.kind == QuizKind.mockTest) {
      return attempt.passed ? "That's a pass" : 'Not a pass yet';
    }
    return attempt.passed ? 'Well done' : 'Keep practising';
  }
}

class _ScoreRing extends StatelessWidget {
  final QuizAttempt attempt;

  const _ScoreRing({required this.attempt});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final score = attempt.score;
    final still = MediaQuery.disableAnimationsOf(context);

    return Semantics(
      label: 'You scored ${score.correct} out of ${score.total}',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: 168,
        child: Stack(
          fit: StackFit.expand,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: score.ratio),
              duration: Duration(milliseconds: still ? 0 : 700),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => CircularProgressIndicator(
                value: value,
                strokeWidth: 14,
                strokeCap: StrokeCap.round,
                backgroundColor: AppColors.line,
                color: attempt.passed ? AppColors.green : AppColors.yellow,
              ),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${score.correct}',
                    style: text.headlineLarge?.copyWith(fontSize: 56),
                  ),
                  Text(
                    'out of ${score.total}',
                    style: text.bodyMedium?.copyWith(color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One mock test section's score, with a tick at the pass mark.
class _SectionResult extends StatelessWidget {
  final String label;
  final QuizScore score;

  const _SectionResult({required this.label, required this.score});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final passed = score.correct >= mockPassMark;
    final accent = passed ? AppColors.green : AppColors.red;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: text.titleMedium)),
            Text('$score', style: text.titleMedium),
          ],
        ),
        const SizedBox(height: 10),
        ProgressBar(
          value: score.ratio,
          marker: mockPassMark / mockQuestionsPerSection,
          color: accent,
        ),
        const SizedBox(height: 10),
        Text(
          passed
              ? 'Passed'
              : 'Needs ${mockPassMark - score.correct} more to pass',
          style: text.bodyMedium?.copyWith(color: accent),
        ),
      ],
    );
  }
}

class _MistakeCard extends StatelessWidget {
  final QuizQuestion question;
  final int answer;

  const _MistakeCard({required this.question, required this.answer});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final image = question.image;
    final explanation = question.explanation;

    Widget line(IconData icon, Color color, String label, String option) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 22, color: color, semanticLabel: label),
            const SizedBox(width: 10),
            Expanded(child: Text(option, style: text.bodyLarge)),
          ],
        );

    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (image != null) ...[
                SignImage(path: image, height: 72, width: 80),
                const SizedBox(width: 16),
              ],
              Expanded(
                child: Text(question.question, style: text.titleMedium),
              ),
            ],
          ),
          const SizedBox(height: 14),
          line(
            Icons.close,
            AppColors.red,
            'Your answer',
            question.options[answer],
          ),
          const SizedBox(height: 8),
          line(
            Icons.check,
            AppColors.green,
            'Correct answer',
            question.options[question.correctOption],
          ),
          if (explanation != null) ...[
            const SizedBox(height: 12),
            Text(
              explanation,
              style: text.bodyMedium?.copyWith(color: AppColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}
