/// How many AI Coach questions are left today, as reported by the server.
class CoachUsage {
  final int limit;
  final int remaining;

  /// Today's date in Ontario, by the server's clock.
  final String day;

  /// Time until questions reset, when this was received. The phone's own
  /// clock isn't used, because it can be wrong.
  final Duration opensIn;

  /// `student`, `network` or `everyone` when that limit has been reached.
  final String? closedBy;

  const CoachUsage({
    required this.limit,
    required this.remaining,
    required this.day,
    required this.opensIn,
    this.closedBy,
  });

  factory CoachUsage.fromJson(Map<String, dynamic> json) => CoachUsage(
        limit: json['limit'] as int,
        remaining: json['remaining'] as int,
        day: json['day'] as String,
        opensIn: Duration(seconds: json['opensInSeconds'] as int),
        closedBy: json['closedBy'] as String?,
      );

  bool get isClosed => closedBy != null;
}

/// Such as `3 h 20 min`. Rounds up, so it never promises too early.
String formatWait(Duration wait) {
  final minutes = (wait.inSeconds / 60).ceil();
  if (minutes <= 1) return '1 min';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (hours == 0) return '$rest min';
  return rest == 0 ? '$hours h' : '$hours h $rest min';
}
