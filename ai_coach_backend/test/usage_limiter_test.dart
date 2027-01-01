import 'dart:io';

import 'package:ai_coach_backend/usage_limiter.dart';
import 'package:test/test.dart';

void main() {
  // 11:59 p.m. on December 25 in Ontario.
  var now = DateTime.utc(2026, 12, 26, 4, 59);
  setUp(() => now = DateTime.utc(2026, 12, 26, 4, 59));

  UsageLimiter limiter({
    int perStudent = 15,
    int perNetwork = 150,
    int perDay = 500,
    File? file,
  }) => UsageLimiter(
    perStudent: perStudent,
    perNetwork: perNetwork,
    perDay: perDay,
    file: file,
    now: () => now,
  );

  test('a student gets 15 questions, then waits for midnight', () {
    final limits = limiter();
    for (var left = 15; left > 0; left--) {
      expect(limits.check('a', 'n').remaining, left);
      expect(limits.reserve('a', 'n'), isNotNull);
    }
    expect(limits.reserve('a', 'n'), isNull);
    final closed = limits.check('a', 'n');
    expect(closed.closedBy, LimitReason.student);
    expect(closed.day, '2026-12-25');
    expect(closed.opensIn, const Duration(minutes: 1));
    expect(limits.reserve('b', 'n'), isNotNull);

    now = now.add(const Duration(minutes: 1));
    final open = limits.check('a', 'n');
    expect(open.remaining, 15);
    expect(open.closedBy, isNull);
    expect(open.day, '2026-12-26');
    expect(open.opensIn, const Duration(hours: 24));
  });

  test('days are the right length when the clocks change', () {
    now = DateTime.utc(2026, 3, 8, 5); // Midnight, spring.
    expect(limiter().check('a', 'n').opensIn, const Duration(hours: 23));
  });

  test('the network and overall limits apply across students', () {
    final network = limiter(perNetwork: 2);
    network.reserve('a', 'n');
    network.reserve('b', 'n');
    expect(network.check('c', 'n').closedBy, LimitReason.network);
    expect(network.check('c', 'other').closedBy, isNull);

    final total = limiter(perDay: 2);
    total.reserve('a', '1');
    total.reserve('b', '2');
    expect(total.reserve('c', '3'), isNull);
    expect(total.check('c', '3').closedBy, LimitReason.everyone);
  });

  test('a refund returns the question, but spent ones stay in the total', () {
    final limits = limiter(perDay: 1);
    limits.refund(limits.reserve('a', 'n')!);
    expect(limits.check('a', 'n').remaining, 15);
    limits.refund(limits.reserve('a', 'n')!, spent: true);
    expect(limits.check('a', 'n').remaining, 15);
    expect(limits.check('a', 'n').closedBy, LimitReason.everyone);
  });

  test("yesterday's refund doesn't change today", () {
    final limits = limiter();
    final late = limits.reserve('a', 'n')!;
    now = now.add(const Duration(minutes: 2));
    limits.reserve('a', 'n');
    limits.refund(late);
    expect(limits.check('a', 'n').remaining, 14);
  });

  test('counts survive a restart, but not a new day', () {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/usage.json');
    limiter(file: file).reserve('a', '10.1.2.3');
    expect(file.readAsStringSync(), isNot(contains('10.1.2.3')));
    expect(limiter(file: file).check('a', 'n').remaining, 14);
    now = now.add(const Duration(minutes: 1));
    expect(limiter(file: file).check('a', 'n').remaining, 15);
    file.writeAsStringSync('{broken');
    expect(limiter(file: file).check('a', 'n').remaining, 15);
  });
}
