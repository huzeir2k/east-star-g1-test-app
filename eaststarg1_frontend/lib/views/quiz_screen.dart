import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/quiz_attempt.dart';
import '../models/quiz_model.dart';
import '../services/progress_service.dart';
import '../theme.dart';
import 'quiz_result_screen.dart';
import 'widgets.dart';

class QuizScreen extends StatefulWidget {
  final String title;
  final QuizKind kind;
  final ProgressService progress;

  /// Picks the questions for an attempt. Called again for "Try again", so
  /// a new mock test gets new questions.
  final List<QuizQuestion> Function() buildQuestions;

  const QuizScreen({
    super.key,
    required this.title,
    required this.kind,
    required this.progress,
    required this.buildQuestions,
  });

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  late final List<QuizQuestion> _questions;
  final List<int> _answers = [];
  final _correctAnswerKey = GlobalKey();
  int? _selectedOption;

  /// Whether the answer to the current question is being shown.
  bool _isRevealed = false;

  /// Practice gives feedback after each answer. A mock test, like the real
  /// one, waits until the end.
  bool get _givesFeedback => widget.kind != QuizKind.mockTest;

  @override
  void initState() {
    super.initState();
    final random = Random();
    _questions = [
      for (final question in widget.buildQuestions()) question.shuffled(random),
    ];
  }

  void _select(int option) {
    if (_isRevealed) return;
    setState(() => _selectedOption = option);
  }

  /// The main button: shows the answer first in practice, then moves on.
  void _continue() {
    if (_selectedOption == null) return;
    if (_givesFeedback && !_isRevealed) {
      setState(() => _isRevealed = true);
      // The feedback takes up room, which can push the right answer out of
      // view on small phones.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final answer = _correctAnswerKey.currentContext;
        if (answer == null) return;
        for (final policy in const [
          ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        ]) {
          Scrollable.ensureVisible(answer, alignmentPolicy: policy);
        }
      });
    } else {
      _next();
    }
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave this quiz?'),
        content: const Text("Your answers so far won't be saved."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep going'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }

  void _next() {
    final selected = _selectedOption;
    if (selected == null) return;

    if (_answers.length < _questions.length - 1) {
      setState(() {
        _answers.add(selected);
        _selectedOption = null;
        _isRevealed = false;
      });
      return;
    }

    final attempt = QuizAttempt(
      kind: widget.kind,
      questions: _questions,
      answers: [..._answers, selected],
    );
    widget.progress.record(attempt, title: widget.title);
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => QuizResultScreen(
          title: widget.title,
          attempt: attempt,
          progress: widget.progress,
          buildQuestions: widget.buildQuestions,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: const Center(
          child: Text('No questions available here yet.'),
        ),
      );
    }

    final index = _answers.length;
    final question = _questions[index];
    final isLast = index == _questions.length - 1;
    final hasStarted = index > 0 || _selectedOption != null;

    return PopScope(
      canPop: !hasStarted,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: CallbackShortcuts(
        // For anyone practising on a computer.
        bindings: {
          for (var i = 0; i < question.options.length; i++)
            SingleActivator(_digitKeys[i]): () => _select(i),
          const SingleActivator(LogicalKeyboardKey.enter): _continue,
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            body: SafeArea(
              child: Column(
                children: [
                  _QuizHeader(
                    title: widget.title,
                    number: index + 1,
                    total: _questions.length,
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      // A new key per question, so each starts at the top.
                      key: ValueKey(index),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      child: CenteredContent(
                        child: _buildQuestion(context, question),
                      ),
                    ),
                  ),
                  _QuizFooter(
                    question: question,
                    wasCorrect: _isRevealed
                        ? _selectedOption == question.correctOption
                        : null,
                    buttonLabel: _givesFeedback && !_isRevealed
                        ? 'Check answer'
                        : isLast
                            ? 'See results'
                            : 'Next question',
                    onPressed: _selectedOption == null ? null : _continue,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuestion(BuildContext context, QuizQuestion question) {
    final image = question.image;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (image != null) ...[
          Panel(
            padding: const EdgeInsets.all(20),
            child: Center(child: SignImage(path: image, height: 132)),
          ),
          const SizedBox(height: 20),
        ],
        Text(
          question.question,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 18),
        for (var i = 0; i < question.options.length; i++) ...[
          _AnswerCard(
            key: i == question.correctOption ? _correctAnswerKey : null,
            letter: String.fromCharCode(65 + i),
            text: question.options[i],
            state: _answerState(i, question),
            onTap: _isRevealed ? null : () => _select(i),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  _AnswerState _answerState(int option, QuizQuestion question) {
    final isSelected = option == _selectedOption;
    if (!_isRevealed) {
      return isSelected ? _AnswerState.selected : _AnswerState.idle;
    }
    if (option == question.correctOption) return _AnswerState.correct;
    return isSelected ? _AnswerState.wrong : _AnswerState.idle;
  }
}

const _digitKeys = [
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
];

class _QuizHeader extends StatelessWidget {
  final String title;
  final int number;
  final int total;

  const _QuizHeader({
    required this.title,
    required this.number,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: CenteredContent(
        maxWidth: 696,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.close),
                  tooltip: 'Leave quiz',
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    title,
                    style: text.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text('$number of $total', style: text.titleMedium),
                const SizedBox(width: 8),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              child: ProgressBar(value: number / total),
            ),
          ],
        ),
      ),
    );
  }
}

enum _AnswerState { idle, selected, correct, wrong }

class _AnswerCard extends StatelessWidget {
  final String letter;
  final String text;
  final _AnswerState state;
  final VoidCallback? onTap;

  const _AnswerCard({
    super.key,
    required this.letter,
    required this.text,
    required this.state,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final (accent, background) = switch (state) {
      _AnswerState.idle => (AppColors.line, Colors.white),
      _AnswerState.selected => (AppColors.green, Colors.white),
      _AnswerState.correct => (AppColors.green, AppColors.greenSoft),
      _AnswerState.wrong => (AppColors.red, AppColors.redSoft),
    };
    final isIdle = state == _AnswerState.idle;
    // Icons as well as colours, so red and green aren't the only clue.
    final badge = switch (state) {
      _AnswerState.correct =>
        const Icon(Icons.check, size: 20, color: Colors.white),
      _AnswerState.wrong =>
        const Icon(Icons.close, size: 20, color: Colors.white),
      _ => Text(
          letter,
          style: TextStyle(
            height: 1.3,
            fontWeight: FontWeight.w800,
            color: isIdle ? AppColors.ink : Colors.white,
          ),
        ),
    };

    return Semantics(
      button: true,
      selected: !isIdle,
      child: Panel(
        onTap: onTap,
        color: background,
        border: BorderSide(color: accent, width: 2),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isIdle ? AppColors.background : accent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: badge,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
            ),
          ],
        ),
      ),
    );
  }
}

/// The main button, with feedback above it once an answer is checked.
class _QuizFooter extends StatelessWidget {
  final QuizQuestion question;

  /// Null until the answer is checked.
  final bool? wasCorrect;
  final String buttonLabel;
  final VoidCallback? onPressed;

  const _QuizFooter({
    required this.question,
    required this.wasCorrect,
    required this.buttonLabel,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final wasCorrect = this.wasCorrect;
    final accent = wasCorrect == false ? AppColors.red : AppColors.green;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: switch (wasCorrect) {
          null => AppColors.background,
          true => AppColors.greenSoft,
          false => AppColors.redSoft,
        },
        border: const Border(top: BorderSide(color: AppColors.line)),
      ),
      child: CenteredContent(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wasCorrect != null) ...[
              Semantics(
                liveRegion: true,
                child: Text(
                  wasCorrect ? 'Correct' : 'Not quite',
                  style: text.titleLarge?.copyWith(color: accent),
                ),
              ),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.25,
                ),
                child: SingleChildScrollView(
                  child: Text(
                    question.explanation ?? '',
                    style: text.bodyLarge,
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            FilledButton(
              onPressed: onPressed,
              child: Text(buttonLabel),
            ),
          ],
        ),
      ),
    );
  }
}
