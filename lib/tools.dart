import 'dart:math' as math;

double calculate(double a, double b, String op) {
  final result = switch (op) {
    '+' => a + b, '−' => a - b, '×' => a * b, '÷' => b == 0 ? double.nan : a / b,
    _ => double.nan,
  };
  if (!result.isFinite) throw const FormatException('Invalid calculation.');
  return result;
}

const units = <String, Map<String, double>>{
  'Distance': {'km': 1000, 'm': 1, 'cm': .01, 'mi': 1609.344, 'ft': .3048},
  'Mass': {'kg': 1, 'g': .001, 'lb': .45359237, 'oz': .028349523125},
  'Volume': {'L': 1, 'mL': .001, 'US gal': 3.785411784, 'UK gal': 4.54609},
  'Temperature': {'°C': 1, '°F': 1, 'K': 1},
};

double convert(double value, String category, String from, String to) {
  final map = units[category];
  if (map == null || !map.containsKey(from) || !map.containsKey(to) || !value.isFinite) {
    throw const FormatException('Invalid conversion.');
  }
  if (category != 'Temperature') return value * map[from]! / map[to]!;
  final c = switch (from) {'°F' => (value - 32) * 5 / 9, 'K' => value - 273.15, _ => value};
  if (c < -273.15 - math.pow(10, -9)) throw const FormatException('Below absolute zero.');
  return switch (to) {'°F' => c * 9 / 5 + 32, 'K' => c + 273.15, _ => c};
}
String formatNumber(double n) {
  final parts = n.toStringAsPrecision(10).split('e');
  final mantissa = parts.first;
  final clean = mantissa.contains('.') ? mantissa.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '') : mantissa;
  return parts.length == 1 ? clean : '$clean' 'e' '${parts.last}';
}
