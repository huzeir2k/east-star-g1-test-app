/// Limits how many questions the AI Coach answers each day.
///
/// Days start at midnight in Ontario, by this server's clock, so changing
/// the time on a phone has no effect.
library usage_limiter;

import 'dart:convert';
import 'dart:io';

import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Which limit has been reached.
enum LimitReason { student, network, everyone }

/// What one student has left today.
class Usage {
  final int limit;
  final int remaining;

  /// Today's date in Ontario, such as `2026-12-25`.
  final String day;

  /// Time until the next midnight in Ontario.
  final Duration opensIn;

  /// Why no more questions are accepted today, or null if they are.
  final LimitReason? closedBy;

  const Usage({
    required this.limit,
    required this.remaining,
    required this.day,
    required this.opensIn,
    required this.closedBy,
  });

  Map<String, dynamic> toJson() => {
    'limit': limit,
    'remaining': remaining,
    'day': day,
    'opensInSeconds': opensIn.inSeconds,
    'closedBy': closedBy?.name,
  };
}

class UsageLimiter {
  final int perStudent;

  /// Higher than [perStudent], because a whole class can share one network.
  final int perNetwork;
  final int perDay;

  /// Where today's counts are kept, so a restart doesn't reset them.
  /// Network addresses are personal information, so they stay in memory.
  final File? file;

  final DateTime Function() _now;
  final tz.Location _ontario;

  String _day = '';
  int _total = 0;
  Map<String, int> _students = {};
  final Map<String, int> _networks = {};

  UsageLimiter({
    this.perStudent = 15,
    this.perNetwork = 150,
    this.perDay = 500,
    this.file,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       _ontario = _loadOntario() {
    _restore();
  }

  static tz.Location _loadOntario() {
    tz_data.initializeTimeZones();
    return tz.getLocation('America/Toronto');
  }

  Usage check(String student, String network) {
    final now = _startDay();
    final used = _students[student] ?? 0;
    return Usage(
      limit: perStudent,
      remaining: (perStudent - used).clamp(0, perStudent),
      day: _day,
      opensIn: tz.TZDateTime(
        _ontario,
        now.year,
        now.month,
        now.day + 1,
      ).difference(now),
      closedBy: used >= perStudent
          ? LimitReason.student
          : _total >= perDay
          ? LimitReason.everyone
          : (_networks[network] ?? 0) >= perNetwork
          ? LimitReason.network
          : null,
    );
  }

  /// Counts a question before it is answered, so that several sent at once
  /// can't slip past the limit. Returns null if a limit has been reached.
  Reservation? reserve(String student, String network) {
    if (check(student, network).closedBy != null) return null;
    _add(student, network, 1);
    _save();
    return Reservation._(_day, student, network);
  }

  /// Gives a question back when the student got no answer. Set [spent] if it
  /// may still have cost something, to keep it in the overall totals.
  void refund(Reservation reservation, {bool spent = false}) {
    _startDay();
    if (reservation._day != _day) return;
    if (spent) {
      _students.update(reservation._student, (n) => n - 1);
    } else {
      _add(reservation._student, reservation._network, -1);
    }
    _save();
  }

  void _add(String student, String network, int count) {
    int add(int n) => n + count;
    _total += count;
    _students.update(student, add, ifAbsent: () => count);
    _networks.update(network, add, ifAbsent: () => count);
  }

  /// Clears the counts if a new day has begun. Returns the time in Ontario.
  tz.TZDateTime _startDay() {
    final now = tz.TZDateTime.from(_now(), _ontario);
    final today = now.toIso8601String().substring(0, 10);
    if (today != _day) {
      _day = today;
      _total = 0;
      _students = {};
      _networks.clear();
    }
    return now;
  }

  void _restore() {
    _startDay();
    final file = this.file;
    if (file == null || !file.existsSync()) return;
    try {
      final saved = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      if (saved['day'] != _day) return;
      final students = (saved['students'] as Map<String, dynamic>)
          .cast<String, int>();
      _total = saved['total'] as int;
      _students = Map.of(students);
    } catch (e) {
      stderr.writeln('Ignoring unreadable usage counts: $e');
    }
  }

  void _save() {
    final file = this.file;
    if (file == null) return;
    try {
      // Replace the file in one step, so a crash can't leave half of it.
      File('${file.path}.tmp')
        ..writeAsStringSync(
          jsonEncode({'day': _day, 'total': _total, 'students': _students}),
        )
        ..renameSync(file.path);
    } catch (e) {
      stderr.writeln('Could not save usage counts: $e');
    }
  }
}

/// A counted question, which can be given back with [UsageLimiter.refund].
class Reservation {
  final String _day;
  final String _student;
  final String _network;

  Reservation._(this._day, this._student, this._network);
}
