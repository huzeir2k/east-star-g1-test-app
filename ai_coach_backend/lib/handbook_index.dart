/// Loads a prebuilt handbook embedding index and finds the most relevant
/// chunks for a given query embedding using cosine similarity.
library handbook_index;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

class IndexedChunk {
  final int index;
  final String text;
  final List<double> embedding;

  IndexedChunk({
    required this.index,
    required this.text,
    required this.embedding,
  });

  factory IndexedChunk.fromJson(Map<String, dynamic> json) => IndexedChunk(
        index: json['index'] as int,
        text: json['text'] as String,
        embedding: (json['embedding'] as List<dynamic>)
            .map((v) => (v as num).toDouble())
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'index': index,
        'text': text,
        'embedding': embedding,
      };
}

class HandbookIndex {
  final List<IndexedChunk> chunks;

  /// The model that made the embeddings. Vectors from different models
  /// can't be compared.
  final String embeddingModel;

  /// False while the index is still being built.
  final bool isComplete;

  HandbookIndex(
    this.chunks, {
    required this.embeddingModel,
    required this.isComplete,
  });

  /// Throws a [FormatException] if the file isn't in the current format.
  static HandbookIndex loadFromFile(File file) {
    final decoded = jsonDecode(file.readAsStringSync());
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('The index is in an old format.');
    }
    return HandbookIndex(
      (decoded['chunks'] as List<dynamic>)
          .map((c) => IndexedChunk.fromJson(c as Map<String, dynamic>))
          .toList(),
      embeddingModel: decoded['embeddingModel'] as String,
      isComplete: decoded['complete'] as bool,
    );
  }

  /// Writes to a temporary file first, so stopping midway can't leave a
  /// damaged index behind.
  void saveToFile(File file) {
    final temp = File('${file.path}.tmp');
    temp.writeAsStringSync(jsonEncode({
      'embeddingModel': embeddingModel,
      'complete': isComplete,
      'chunks': chunks.map((c) => c.toJson()).toList(),
    }));
    temp.renameSync(file.path);
  }

  /// Returns the [topK] chunks whose embeddings are most similar to
  /// [queryEmbedding], ordered from most to least relevant.
  List<IndexedChunk> topMatches(List<double> queryEmbedding, {int topK = 5}) {
    final scored = chunks
        .map((c) => MapEntry(c, _cosineSimilarity(c.embedding, queryEmbedding)))
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return scored.take(topK).map((e) => e.key).toList();
  }
}

double _cosineSimilarity(List<double> a, List<double> b) {
  var dot = 0.0, normA = 0.0, normB = 0.0;
  for (var i = 0; i < a.length; i++) {
    dot += a[i] * b[i];
    normA += a[i] * a[i];
    normB += b[i] * b[i];
  }
  if (normA == 0 || normB == 0) return 0;
  return dot / (sqrt(normA) * sqrt(normB));
}
