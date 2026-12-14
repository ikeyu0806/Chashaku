import 'dart:convert';
import 'dart:io';

/// One limit of the plan.
class LimitWindow {
  const LimitWindow(this.used, {this.resetsAt});

  /// Percent used. A spend limit can go above 100.
  final int used;
  final DateTime? resetsAt;

  int get left => (100 - used).clamp(0, 100);
}

/// The plan limits at one moment. A limit that has been reset since, or that
/// is older than its own length, says nothing any more and reads as null.
class PlanLimits {
  const PlanLimits({
    required this.at,
    this.fiveHour,
    this.week,
    this.others = const {},
  });

  final DateTime at;
  final LimitWindow? fiveHour;
  final LimitWindow? week;

  /// Any further limits, such as the weekly ones of single models, by name.
  final Map<String, LimitWindow> others;

  static const fiveHourLength = Duration(hours: 5);
  static const weekLength = Duration(days: 7);

  bool get isEmpty => fiveHour == null && week == null && others.isEmpty;

  int? fiveHourLeft(DateTime now) => _left(fiveHour, fiveHourLength, now);
  int? weekLeft(DateTime now) => _left(week, weekLength, now);

  int? otherLeft(String name, DateTime now) =>
      _left(others[name], weekLength, now);

  int? _left(LimitWindow? w, Duration length, DateTime now) {
    if (w == null || now.difference(at) >= length) return null;
    final reset = w.resetsAt;
    return reset != null && !now.isBefore(reset) ? null : w.left;
  }

  /// Reads the text of Claude Code's `/usage`, taken at [at]:
  ///
  ///     Current session: 43% used · resets Dec 10 at 9:10pm (Asia/Tokyo)
  ///     Current week (all models): 13% used · resets Dec 17 at 2am (Asia/Tokyo)
  ///
  /// It is meant for people, so lines that look different are passed over.
  static PlanLimits parseUsage(String text, DateTime at) {
    LimitWindow? fiveHour, week;
    final others = <String, LimitWindow>{};
    final line = RegExp(r'^(.+?): (\d+)% used(?: · resets (.+))?$');
    for (final l in const LineSplitter().convert(text)) {
      final m = line.firstMatch(l.trim());
      if (m == null) continue;
      final w = LimitWindow(
        int.parse(m[2]!),
        resetsAt: m[3] == null ? null : parseReset(m[3]!, at),
      );
      switch (m[1]!) {
        case 'Current session':
          fiveHour = w;
        case 'Current week (all models)' || 'Current week':
          week = w;
        case final name:
          others[RegExp(r'^Current week \((.+)\)$').firstMatch(name)?[1] ??
                  name] =
              w;
      }
    }
    return PlanLimits(at: at, fiveHour: fiveHour, week: week, others: others);
  }

  /// `Dec 10 at 9:10pm (Asia/Tokyo)` or `9:10pm (Asia/Tokyo)`, in this Mac's
  /// time zone: the first such moment that is not before [now].
  static DateTime? parseReset(String text, DateTime now) {
    final m = RegExp(
      r'^(?:([A-Z][a-z]{2}) (\d{1,2})(?:,? at|,) )?(\d{1,2})(?::(\d{2}))?(am|pm)\b',
    ).firstMatch(text);
    if (m == null) return null;
    final hour = int.parse(m[3]!) % 12 + (m[5] == 'pm' ? 12 : 0);
    final minute = int.parse(m[4] ?? '0');
    // The text leaves out seconds, so allow the current minute.
    final floor = now.subtract(const Duration(minutes: 1));
    if (m[1] == null) {
      final t = DateTime(now.year, now.month, now.day, hour, minute);
      return t.isBefore(floor)
          ? DateTime(now.year, now.month, now.day + 1, hour, minute)
          : t;
    }
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final month = months.indexOf(m[1]!) + 1;
    if (month == 0) return null;
    final t = DateTime(now.year, month, int.parse(m[2]!), hour, minute);
    if (!t.isBefore(floor)) return t;
    // A date long past belongs to next year; one just past has been reset.
    return now.difference(t) > const Duration(days: 180)
        ? DateTime(now.year + 1, month, int.parse(m[2]!), hour, minute)
        : t;
  }

  /// Reads `plan-usage-history.json`, an internal file of the Claude app that
  /// is updated irregularly. Null when missing or unlike what we know.
  static PlanLimits? readHistory(String path) {
    try {
      return parseHistory(File(path).readAsStringSync());
    } on FileSystemException {
      return null;
    }
  }

  static PlanLimits? parseHistory(String text) {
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
        LimitWindow? window(String key) => switch (u[key]) {
          final num n => LimitWindow(n.round()),
          _ => null,
        };
        latest = PlanLimits(at: at, fiveHour: window('fh'), week: window('sd'));
      }
      return latest;
    } on FormatException {
      return null;
    }
  }
}

/// The month's spend on usage credits, against the limit set for this user.
/// Amounts are in minor units, such as cents.
class SpendLimit {
  const SpendLimit({
    required this.at,
    required this.used,
    required this.currency,
    this.limit,
    this.utilization,
  });

  final DateTime at;
  final num used;
  final String currency;

  /// Null when no limit of the user's own applies.
  final num? limit;

  /// Percent used, as Claude reported it.
  final num? utilization;

  /// Percent used, which can go above 100; null without a limit.
  int? get usedPercent {
    final l = limit;
    if (l == null) return null;
    final u = utilization ?? (l > 0 ? used / l * 100 : 100);
    return u.round();
  }

  /// Percent left. Null without a limit, and once the month of the reading
  /// has passed.
  int? left(DateTime now) {
    final u = usedPercent;
    if (u == null || !sameMonth(at, now)) return null;
    return (100 - u).clamp(0, 100);
  }

  /// Spend reads as nothing in a month it was not read in.
  static bool sameMonth(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month;

  /// Reads `usage_report.rate_limits.extra_usage` of `/usage`. Null while
  /// usage credits are off, or when it looks unlike what we know.
  static SpendLimit? parse(Object? extra, DateTime at) {
    if (extra is! Map<String, Object?> || extra['is_enabled'] != true) {
      return null;
    }
    final used = extra['used_credits'];
    final limit = extra['monthly_limit'];
    final utilization = extra['utilization'];
    final currency = extra['currency'];
    if (used is! num || (limit != null && limit is! num)) return null;
    return SpendLimit(
      at: at,
      used: used,
      limit: limit as num?,
      utilization: utilization is num ? utilization : null,
      currency: currency is String ? currency.toUpperCase() : 'USD',
    );
  }
}
