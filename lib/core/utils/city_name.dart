/// Returns a trimmed city name when it is safe to store and display.
String? normalizeCityName(String? value) {
  final city = value?.trim() ?? '';
  final runes = city.runes;
  if (runes.length < 2 ||
      runes.length > 100 ||
      runes.any((rune) => rune < 32 || (rune >= 127 && rune <= 159))) {
    return null;
  }
  return city;
}
