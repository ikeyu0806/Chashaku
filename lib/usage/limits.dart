import 'dart:convert';
import 'dart:io';

/// The plan limits, as the Claude app last wrote them down.
///
/// `plan-usage-history.json` is an internal file of the Claude app. It is
/// updated irregularly and says nothing about resets, so a reading older than
/// its own window is worthless and reported as null.
class PlanLimits {
  const PlanLimits({required this.at, this.fiveHour, this.week});

  final DateTime at;

  /// Percent used.
  final int? fiveHour;
  final int? week;

  static const fiveHourWindow = Duration(hours: 5);
  static const weekWindow = Duration(days: 7);

  int? fiveHourLeft(DateTime now) => _left(fiveHour, fiveHourWindow, now);
  int? weekLeft(DateTime now) => _left(week, weekWindow, now);

  int? _left(int? used, Duration window, DateTime now) =>
      used == null || now.difference(at) >= window
      ? null
      : (100 - used).clamp(0, 100);

  /// Null when the file is missing or looks different from what we know.
  static PlanLimits? read(String path) {
    try {
      return parse(File(path).readAsStringSync());
    } on FileSystemException {
      return null;
    }
  }

  static PlanLimits? parse(String text) {
    try {
      final j = jsonDecode(text);
      if (j is! Map<String, Object?>) return null;
      final samples = j['samples'];
      if (samples is! List<Object?>) return null;
      PlanLimits? latest;
      for (final s in samples) {
        if (s is! Map<String, Object?>) continue;
        final t = s['t'], u = s['u'];
        if (t is! int || u is! Map<String, Object?>) continue;
        final at = DateTime.fromMillisecondsSinceEpoch(t);
        if (latest != null && !at.isAfter(latest.at)) continue;
        int? percent(String key) => switch (u[key]) {
          final num n => n.round(),
          _ => null,
        };
        latest = PlanLimits(
          at: at,
          fiveHour: percent('fh'),
          week: percent('sd'),
        );
      }
      return latest;
    } on FormatException {
      return null;
    }
  }
}
