/// One-time (or re-run-when-the-handbook-changes) script that reads
/// `data/handbook.txt`, splits it into chunks, embeds each chunk with
/// Gemini, and writes the result to `data/handbook_index.json`.
///
/// Progress is saved along the way. If it stops early, run it again: only
/// chunks that are new or changed get embedded.
///
/// Usage:
///   GEMINI_API_KEY=your_key dart run bin/build_index.dart
library build_index;

import 'dart:io';

import 'package:ai_coach_backend/gemini_client.dart';
import 'package:ai_coach_backend/handbook_chunker.dart';
import 'package:ai_coach_backend/handbook_index.dart';

const _saveEvery = 25;

Future<void> main() async {
  final apiKey = Platform.environment['GEMINI_API_KEY'];
  if (apiKey == null || apiKey.isEmpty) {
    stderr.writeln(
      'Missing GEMINI_API_KEY environment variable.\n'
      'Run like: GEMINI_API_KEY=your_key dart run bin/build_index.dart',
    );
    exitCode = 1;
    return;
  }

  final handbookFile = File('data/handbook.txt');
  if (!handbookFile.existsSync()) {
    stderr.writeln('Could not find data/handbook.txt');
    exitCode = 1;
    return;
  }

  final chunks = buildHandbookChunks(handbookFile);
  stdout.writeln('Split handbook into ${chunks.length} chunks.');

  final outFile = File('data/handbook_index.json');
  final embeddings = _loadExistingEmbeddings(outFile);

  void save({required bool isComplete}) {
    HandbookIndex(
      [
        for (final chunk in chunks)
          if (embeddings[chunk.text] case final embedding?)
            IndexedChunk(
              index: chunk.index,
              text: chunk.text,
              embedding: embedding,
            ),
      ],
      embeddingModel: embeddingModel,
      isComplete: isComplete,
    ).saveToFile(outFile);
  }

  final missing = chunks.where((c) => !embeddings.containsKey(c.text)).toList();
  if (missing.length < chunks.length) {
    stdout.writeln(
      'Reusing ${chunks.length - missing.length} chunks from the last run.',
    );
  }

  // Waits much longer than the server does, because free-tier limits reset
  // each minute and nobody is waiting for an answer.
  final client = GeminiClient(
    apiKey,
    maxAttempts: 6,
    retryDelay: const Duration(seconds: 5),
  );

  try {
    for (var i = 0; i < missing.length; i++) {
      stdout.writeln('Embedding chunk ${i + 1}/${missing.length}...');
      final text = missing[i].text;
      embeddings[text] = await client.embedText(
        text,
        taskType: 'RETRIEVAL_DOCUMENT',
      );
      if ((i + 1) % _saveEvery == 0) save(isComplete: false);
    }
  } on GeminiException catch (e) {
    save(isComplete: false);
    stderr.writeln(
      '${e.message}\n\n'
      'Stopped early, but progress is saved. Run this again to continue.',
    );
    exitCode = 1;
    return;
  } finally {
    client.close();
  }

  save(isComplete: true);
  stdout.writeln('Wrote index with ${chunks.length} chunks to ${outFile.path}');
}

/// Embeddings from an earlier run, by chunk text. Empty if there are none
/// we can use.
Map<String, List<double>> _loadExistingEmbeddings(File file) {
  if (!file.existsSync()) return {};
  try {
    final index = HandbookIndex.loadFromFile(file);
    if (index.embeddingModel != embeddingModel) return {};
    return {for (final chunk in index.chunks) chunk.text: chunk.embedding};
  } catch (e) {
    stdout.writeln('Ignoring the existing index: $e');
    return {};
  }
}
