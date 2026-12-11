import 'models.dart';

/// How far back the numbers go.
enum Period {
  today('今日', 1),
  week('7日間', 7),
  month('30日間', 30),
  all('全期間', null);

  const Period(this.label, this.days);

  final String label;
  final int? days;

  /// The first day of the period ending at [now]; null for everything.
  String? from(DateTime now) => days == null
      ? null
      : dayOf(DateTime(now.year, now.month, now.day - days! + 1));
}
