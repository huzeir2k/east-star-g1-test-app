/// Splits the handbook's extracted plain text into overlapping chunks
/// small enough to embed and feed to the model as retrieval context.
library handbook_chunker;

import 'dart:io';

/// A chunk of handbook text, ready to be embedded.
class HandbookChunk {
  final int index;
  final String text;

  HandbookChunk({required this.index, required this.text});
}

/// Reads the handbook text file and splits it into chunks of roughly
/// [targetChars] characters, breaking on blank lines (paragraph
/// boundaries) so we don't cut sentences in half, with a small overlap
/// between consecutive chunks so context isn't lost at the edges.
List<HandbookChunk> buildHandbookChunks(
  File handbookFile, {
  int targetChars = 1200,
  int overlapChars = 150,
}) {
  final rawText = handbookFile.readAsStringSync();

  // Split on blank-line boundaries to get paragraph-ish blocks.
  final paragraphs = rawText
      .split(RegExp(r'\n\s*\n'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();

  final chunks = <HandbookChunk>[];
  final buffer = StringBuffer();

  void flush() {
    final text = buffer.toString().trim();
    if (text.isNotEmpty) {
      chunks.add(HandbookChunk(index: chunks.length, text: text));
    }
    buffer.clear();
  }

  for (final paragraph in paragraphs) {
    if (buffer.length + paragraph.length > targetChars && buffer.isNotEmpty) {
      final current = buffer.toString();
      flush();
      // Carry a small tail of the previous chunk forward for continuity.
      if (overlapChars > 0 && current.length > overlapChars) {
        buffer.write(current.substring(current.length - overlapChars));
        buffer.write('\n\n');
      }
    }
    buffer.write(paragraph);
    buffer.write('\n\n');
  }
  flush();

  return chunks;
}
