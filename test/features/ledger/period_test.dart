import 'package:chashaku/features/ledger/period.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('periods start on the right day', () {
    final now = DateTime(2026, 3, 2, 10);
    expect(Period.today.from(now), '2026-03-02');
    expect(Period.week.from(now), '2026-02-24');
    expect(Period.all.from(now), isNull);
  });
}
