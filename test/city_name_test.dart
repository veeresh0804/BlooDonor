import 'package:flutter_test/flutter_test.dart';
import 'package:bloodonor/core/utils/city_name.dart';

void main() {
  test('city names are trimmed and preserve international characters', () {
    expect(normalizeCityName('  Hyderabad  '), 'Hyderabad');
    expect(normalizeCityName('São Paulo'), 'São Paulo');
    expect(normalizeCityName('मुंबई'), 'मुंबई');
  });

  test('empty, control-character and oversized city names are rejected', () {
    expect(normalizeCityName(' '), isNull);
    expect(normalizeCityName('X'), isNull);
    expect(normalizeCityName('New\nDelhi'), isNull);
    expect(normalizeCityName(List.filled(101, 'A').join()), isNull);
  });
}
