/// `8,640`, `10.8万`, `447万`, `8.7億`.
String formatCount(int n) {
  if (n < 10000) {
    return n.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+$)'),
      (_) => ',',
    );
  }
  String scaled(double v) => v < 99.95
      ? v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')
      : v.round().toString();
  // 9,999.5万 and up would round to 10000万.
  return n < 99995000 ? '${scaled(n / 1e4)}万' : '${scaled(n / 1e8)}億';
}

/// How long ago, for the age of a reading: `たった今`, `12分前`, `7時間前`.
String formatAgo(DateTime at, DateTime now) {
  final d = now.difference(at);
  if (d.inMinutes < 1) return 'たった今';
  if (d.inHours < 1) return '${d.inMinutes}分前';
  if (d.inDays < 1) return '${d.inHours}時間前';
  return '${d.inDays}日前';
}

/// `12/10 16:21`.
String formatMoment(DateTime t) =>
    '${t.month}/${t.day} ${t.hour}:${t.minute.toString().padLeft(2, '0')}';

/// An amount in minor units, such as cents: `$314.12`, `¥1,234`, `12.50 CHF`.
String formatMoney(num minor, String currency) {
  final c = currency.toUpperCase();
  final whole = const {'JPY', 'KRW', 'VND', 'CLP', 'ISK'}.contains(c);
  final value = whole ? minor : minor / 100;
  final fixed = value.toStringAsFixed(whole ? 0 : 2).split('.');
  final grouped = fixed.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+$)'),
    (_) => ',',
  );
  final amount = fixed.length > 1 ? '$grouped.${fixed[1]}' : grouped;
  return switch (c) {
    'USD' => '\$$amount',
    'EUR' => '€$amount',
    'GBP' => '£$amount',
    'JPY' => '¥$amount',
    _ => '$amount $c',
  };
}
