import 'package:flutter_test/flutter_test.dart';
import 'package:ark_survival/tools.dart';

void main() {
  test('arithmetic', () {
    expect(calculate(4, 2, '+'), 6);
    expect(calculate(4, 2, '−'), 2);
    expect(calculate(4, 2, '×'), 8);
    expect(calculate(4, 2, '÷'), 2);
    expect(() => calculate(4, 0, '÷'), throwsFormatException);
  });
  test('converts distance and temperature', () {
    expect(convert(1, 'Distance', 'mi', 'm'), 1609.344);
    expect(convert(32, 'Temperature', '°F', '°C'), closeTo(0, .00001));
    expect(convert(0, 'Temperature', '°C', 'K'), closeTo(273.15, .00001));
    expect(() => convert(-500, 'Temperature', '°C', 'K'), throwsFormatException);
  });
  test('preserves exponents and integer zeroes', () {
    expect(formatNumber(100), '100');
    expect(formatNumber(1e20), '1e+20');
    expect(formatNumber(0), '0');
  });
}
