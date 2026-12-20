import 'dart:io';

import 'package:ai_coach_backend/handbook_chunker.dart';
import 'package:ai_coach_backend/handbook_index.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('ai_coach_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('chunks keep every paragraph whole', () {
    final paragraphs = [for (var i = 0; i < 10; i++) 'Paragraph $i ' * 5];
    final file = File('${dir.path}/handbook.txt')
      ..writeAsStringSync(paragraphs.join('\n\n'));

    final chunks =
        buildHandbookChunks(file, targetChars: 200, overlapChars: 20);

    expect(chunks.length, greaterThan(1));
    for (final paragraph in paragraphs) {
      expect(chunks.any((c) => c.text.contains(paragraph.trim())), isTrue);
    }
  });

  test('an index can be saved, loaded and searched', () {
    final file = File('${dir.path}/index.json');
    HandbookIndex(
      [
        IndexedChunk(index: 0, text: 'parking', embedding: [1, 0]),
        IndexedChunk(index: 1, text: 'signs', embedding: [0, 1]),
      ],
      embeddingModel: 'test-model',
      isComplete: false,
    ).saveToFile(file);

    final loaded = HandbookIndex.loadFromFile(file);
    expect(loaded.embeddingModel, 'test-model');
    expect(loaded.isComplete, isFalse);
    expect(loaded.topMatches([0.1, 0.9], topK: 1).single.text, 'signs');
  });

  test('an index in the old format is rejected', () {
    final file = File('${dir.path}/index.json')..writeAsStringSync('[]');
    expect(() => HandbookIndex.loadFromFile(file), throwsFormatException);
  });
}
