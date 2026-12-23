/// Outils de texte pour le mode simplifié de Lou : normalisation et
/// correspondance tolérante aux fautes de frappe.
class LouText {
  LouText._();

  static const _accents = {
    'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ã': 'a',
    'ç': 'c',
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'î': 'i', 'ï': 'i', 'í': 'i',
    'ô': 'o', 'ö': 'o', 'ó': 'o',
    'ù': 'u', 'û': 'u', 'ü': 'u', 'ú': 'u',
    'ÿ': 'y', 'œ': 'oe', 'æ': 'ae',
  };

  /// Minuscules, sans accents ni ponctuation, espaces simples.
  static String normalize(String input) {
    final lower = input.toLowerCase();
    final sb = StringBuffer();
    for (final ch in lower.split('')) {
      sb.write(_accents[ch] ?? ch);
    }
    return sb
        .toString()
        .replaceAll(RegExp(r"[^a-z0-9@.\s]"), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static List<String> tokens(String normalized) =>
      normalized.split(' ').where((t) => t.isNotEmpty).toList();

  /// Distance d'édition (Levenshtein), bornée pour rester rapide.
  static int distance(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0);
      cur[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost]
            .reduce((x, y) => x < y ? x : y);
      }
      prev = cur;
    }
    return prev[b.length];
  }

  /// Vrai si [keyword] apparaît dans le texte :
  /// - expression (avec espace) : contenue telle quelle ;
  /// - mot : un mot du texte commence par lui, ou en est très proche
  ///   (1 faute à partir de 6 lettres, 2 à partir de 9). Les mots-clés courts
  ///   restent exacts pour éviter les faux positifs (« fuite » ≠ « suite »).
  static bool matches(String normalized, List<String> toks, String keyword) {
    if (keyword.contains(' ')) return normalized.contains(keyword);
    final tolerance = keyword.length >= 9 ? 2 : (keyword.length >= 6 ? 1 : 0);
    for (final t in toks) {
      if (t.startsWith(keyword)) return true;
      if (tolerance == 0 || (t.length - keyword.length).abs() > tolerance + 2) continue;
      // Compare aussi le début du mot (le mot-clé est souvent un radical).
      final head = t.length > keyword.length ? t.substring(0, keyword.length) : t;
      if (distance(t, keyword) <= tolerance || distance(head, keyword) <= tolerance) {
        return true;
      }
    }
    return false;
  }

  static bool any(String normalized, List<String> toks, List<String> keywords) =>
      keywords.any((k) => matches(normalized, toks, k));
}
