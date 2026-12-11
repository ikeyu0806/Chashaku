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
}
