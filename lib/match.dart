/// Rules for pairing a TCGdex card with a TCGplayer product. When in doubt
/// they say no: a missing price is better than a wrong one.
library;

String plain(String text) => text
    .toLowerCase()
    .replaceAll(RegExp('[éèê]'), 'e')
    .replaceAll('&', 'and')
    .replaceAll('δ', 'delta')
    .replaceAll('★', 'star')
    .replaceAll(RegExp('[^a-z0-9]'), '');

/// "SWSH12: Silver Tempest" and "SV: Scarlet & Violet 151" lose their prefix.
String groupTitle(String name) {
  final i = name.indexOf(': ');
  return i < 0 ? name : name.substring(i + 2);
}

/// "007/165" is "7", "TG06/TG30" is "TG6", "SWSH001" is "SWSH1".
String cardNumber(String raw) => Uri.decodeComponent(raw.replaceAll(RegExp(r'%(?![0-9A-Fa-f]{2})'), '%25'))
    .split('/')
    .first
    .trim()
    .toUpperCase()
    .replaceAllMapped(RegExp(r'(^|[A-Z\-])0+(?=\d)'), (m) => m[1]!);

/// "Charizard ex - 199/165" and "Pikachu (Poke Ball Pattern)" lose the extras.
String productTitle(String name) => name
    .replaceAll(RegExp(r'\s*[\(\[][^\)\]]*[\)\]]'), '')
    .replaceAll(RegExp(r'\s+-\s+[A-Z]*\d+[A-Za-z]*(/\S+)?\s*$'), '')
    .trim();

/// The words in brackets, such as "Master Ball Pattern", or null.
String? productNote(String name) {
  final notes = RegExp(r'[\(\[]([^\)\]]*)[\)\]]')
      .allMatches(name)
      .map((m) => m[1]!.trim())
      .where((n) => n.isNotEmpty && !RegExp(r'^[A-Z]*\d+(/\S+)?$').hasMatch(n))
      .toList();
  return notes.isEmpty ? null : notes.join(', ');
}

bool sameName(String card, String product) {
  final a = plain(card), b = plain(productTitle(product));
  if (a.isEmpty || b.isEmpty) return false;
  return a == b || (a.length > 3 && b.length > 3 && (a.contains(b) || b.contains(a)));
}

int? cents(Object? dollars) {
  if (dollars is! num || dollars <= 0) return null;
  return (dollars * 100).round();
}

/// "SM3+" on one site is "SM3p" on the other.
String setCode(String code) => code.toLowerCase().replaceAll('+', 'p');

/// Stamped versions cost more or less than the ordinary card, so their price
/// must never stand in for it.
bool isSpecialPrint(String? note) =>
    note != null &&
    RegExp('prerelease|staff|exclusive|stamp|league|winner|championship|pattern|jumbo|error', caseSensitive: false)
        .hasMatch(note);

/// True when [name] shares no word with the English name that the same
/// Japanese card has almost everywhere else.
bool nameConflicts(String name, Map<String, int> seen) {
  final total = seen.values.fold(0, (a, b) => a + b);
  final top = seen.entries.reduce((a, b) => b.value > a.value ? b : a);
  if (total < 4 || top.value < total * 0.7) return false;
  Set<String> words(String t) => t.toLowerCase().split(RegExp('[^a-z0-9]+')).where((w) => w.length > 1 && w != 'energy').toSet();
  return words(name).intersection(words(top.key)).isEmpty;
}
