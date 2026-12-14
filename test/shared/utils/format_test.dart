import 'package:chashaku/shared/utils/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formats counts', () {
    expect(formatCount(0), '0');
    expect(formatCount(8640), '8,640');
    expect(formatCount(108189), '10.8万');
    expect(formatCount(4497700), '450万');
    expect(formatCount(873403156), '8.7億');
    expect(formatCount(99999999), '1億');
  });

  test('formats money in minor units', () {
    expect(formatMoney(31412, 'USD'), r'$314.12');
    expect(formatMoney(123456789, 'usd'), r'$1,234,567.89');
    expect(formatMoney(5, 'EUR'), '€0.05');
    expect(formatMoney(1234, 'JPY'), '¥1,234');
    expect(formatMoney(1250, 'CHF'), '12.50 CHF');
  });
}
