import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../models/quiz_attempt.dart';
import '../models/quiz_model.dart';
import '../services/ai_coach_service.dart';
import '../services/progress_service.dart';
import '../theme.dart';
import 'quiz_screen.dart';
import 'widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeData {
  final List<QuizCategory> categories;
  final ProgressService progress;

  _HomeData(this.categories, this.progress);
}

class _HomeScreenState extends State<HomeScreen> {
  late final Future<_HomeData> _dataFuture = _load();

  Future<_HomeData> _load() async {
    final jsonString = await rootBundle.loadString('lib/assets/data.json');
    final jsonMap = jsonDecode(jsonString) as Map<String, dynamic>;
    final categories = (jsonMap['categories'] as List<dynamic>)
        .map((c) => QuizCategory.fromJson(c as Map<String, dynamic>))
        .toList();
    return _HomeData(categories, await ProgressService.load());
  }

  void _openQuiz({
    required String title,
    required QuizKind kind,
    required ProgressService progress,
    required List<QuizQuestion> Function() buildQuestions,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => QuizScreen(
          title: title,
          kind: kind,
          progress: progress,
          buildQuestions: buildQuestions,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: FutureBuilder<_HomeData>(
          future: _dataFuture,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Text('Failed to load quiz data: ${snapshot.error}'),
              );
            }
            final data = snapshot.data;
            if (data == null) {
              return const Center(child: CircularProgressIndicator());
            }
            // Rebuilds whenever a finished quiz is recorded.
            return ListenableBuilder(
              listenable: data.progress,
              builder: (context, _) => _buildContent(context, data),
            );
          },
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, _HomeData data) {
    final isWide = MediaQuery.sizeOf(context).width >= 860;
    final mockTest = _MockTestSign(
      lastTest: data.progress.mockTests.lastOrNull,
      onStart: () => _openQuiz(
        title: 'Mock G1 Test',
        kind: QuizKind.mockTest,
        progress: data.progress,
        buildQuestions: () => buildMockTest(data.categories, Random()),
      ),
    );
    final practice = _buildPractice(context, data);

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? 32 : 16,
        vertical: isWide ? 32 : 12,
      ),
      child: CenteredContent(
        maxWidth: isWide ? 1040 : 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Header(),
            SizedBox(height: isWide ? 32 : 16),
            if (isWide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: mockTest),
                  const SizedBox(width: 40),
                  Expanded(child: practice),
                ],
              )
            else ...[
              mockTest,
              const SizedBox(height: 28),
              practice,
            ],
            const SizedBox(height: 18),
            const _Disclaimer(),
          ],
        ),
      ),
    );
  }

  Widget _buildPractice(BuildContext context, _HomeData data) {
    final progress = data.progress;

    List<QuizQuestion> weakQuestions() => [
          for (final category in data.categories)
            for (final question in category.questions)
              if (progress.missedIds.contains(question.id)) question,
        ];
    final weakCount = weakQuestions().length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Practice', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        if (weakCount > 0) ...[
          _PracticeTile(
            leading: WarningDiamond(label: '$weakCount'),
            title: 'Weak questions',
            subtitle: 'Retry what you missed',
            onTap: () => _openQuiz(
              title: 'Weak Questions',
              kind: QuizKind.weakQuestions,
              progress: progress,
              buildQuestions: () => weakQuestions()..shuffle(),
            ),
          ),
          const SizedBox(height: 10),
        ],
        for (final category in data.categories) ...[
          _categoryTile(category, progress),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _categoryTile(QuizCategory category, ProgressService progress) {
    final best = progress.category(category.name)?.best;
    final image = category.image;
    return _PracticeTile(
      leading: image == null
          ? const Icon(Icons.quiz_outlined, size: 40, color: AppColors.green)
          : SignImage(path: image, height: 52, width: 56),
      title: category.name,
      subtitle: best == null
          ? '${category.questions.length} questions'
          : 'Best score $best',
      progress: best?.ratio,
      onTap: () => _openQuiz(
        title: category.name,
        kind: QuizKind.category,
        progress: progress,
        buildQuestions: () => List.of(category.questions)..shuffle(),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        Image.asset(
          'lib/assets/images/logo/logo.png',
          height: 84,
          filterQuality: FilterQuality.medium,
          semanticLabel: 'East Star Driving School',
        ),
        const Spacer(),
        if (AiCoachService.isAvailable)
          TextButton.icon(
            onPressed: () => Navigator.pushNamed(context, '/ai_coach'),
            icon: const Icon(Icons.chat_bubble_outline, size: 20),
            label: const Text('AI Coach'),
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              textStyle: text.titleMedium,
            ),
          ),
      ],
    );
  }
}

/// Google Play requires apps with government information to say where it comes
/// from and that they don't represent the government.
class _Disclaimer extends StatelessWidget {
  const _Disclaimer();

  @override
  Widget build(BuildContext context) {
    return SelectableText(
      'A study aid from East Star Driving School. Not affiliated with, or '
      'endorsed by, the Government of Ontario or DriveTest. Based on the '
      "Official MTO Driver's Handbook: "
      'ontario.ca/document/official-mto-drivers-handbook',
      style: Theme.of(context)
          .textTheme
          .bodyMedium
          ?.copyWith(fontSize: 13, color: AppColors.muted),
    );
  }
}

/// The mock test, laid out like a highway distance sign.
class _MockTestSign extends StatelessWidget {
  final MockTestRecord? lastTest;
  final VoidCallback onStart;

  const _MockTestSign({required this.lastTest, required this.onStart});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final last = lastTest;

    Widget row(String label, int number) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: text.titleLarge?.copyWith(color: Colors.white),
                ),
              ),
              Text(
                '$number',
                style: text.headlineSmall?.copyWith(color: Colors.white),
              ),
            ],
          ),
        );

    return GuideSign(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Mock G1 Test',
            style: text.headlineLarge?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 18),
          for (final section in QuizSection.values)
            row(section.label, mockQuestionsPerSection),
          const SizedBox(height: 12),
          Text(
            last == null
                ? 'Get $mockPassMark right in each part to pass, '
                    'like the real test.'
                : 'Last test: ${last.score}, '
                    '${last.passed ? 'passed' : 'not passed'}. '
                    'You need $mockPassMark in each part.',
            style: text.bodyLarge?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: onStart,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppColors.green,
            ),
            child: const Text('Start test'),
          ),
        ],
      ),
    );
  }
}

class _PracticeTile extends StatelessWidget {
  final Widget leading;
  final String title;
  final String subtitle;
  final double? progress;
  final VoidCallback onTap;

  const _PracticeTile({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final progress = this.progress;

    return Panel(
      onTap: onTap,
      child: Row(
        children: [
          SizedBox(width: 56, child: Center(child: leading)),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleMedium),
                Text(
                  subtitle,
                  style: text.bodyMedium?.copyWith(color: AppColors.muted),
                ),
                if (progress != null) ...[
                  const SizedBox(height: 8),
                  ProgressBar(value: progress, height: 6),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Icon(Icons.chevron_right, color: AppColors.muted),
        ],
      ),
    );
  }
}
