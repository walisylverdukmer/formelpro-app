import '../models/lou_context.dart';
import 'lou_lexicon.dart';
import 'lou_text.dart';

/// Un métier reconnu, adossé à une catégorie réelle de la base.
class LouServiceMatch {
  final LouCategory category;
  final LouServiceDef? def;
  final double score;

  const LouServiceMatch(this.category, this.def, this.score);

  String get phrase => def?.phrase ?? 'un professionnel « ${category.nom} »';
  List<String> get dbTerms => def?.dbTerms ?? const [];
}

/// Résultat de l'analyse métier d'un message.
class LouServiceAnalysis {
  /// Métier retenu (null si aucun ou si ambigu).
  final LouServiceMatch? best;

  /// Choix à proposer quand le besoin est ambigu.
  final List<LouServiceMatch> options;

  /// Question de précision adaptée (besoin vague).
  final String? question;

  const LouServiceAnalysis({this.best, this.options = const [], this.question});

  static const none = LouServiceAnalysis();
  bool get isAmbiguous => best == null && options.length > 1;
  bool get found => best != null;
}

/// Associe une formulation libre aux métiers réellement présents en base.
class ServiceMatcher {
  const ServiceMatcher();

  LouServiceAnalysis analyze(String normalized, List<String> tokens, List<LouCategory> categories) {
    if (normalized.isEmpty || categories.isEmpty) return LouServiceAnalysis.none;
    final bySlug = {for (final c in categories) LouText.normalize(c.slug): c};

    // 1. Score de chaque métier du lexique présent en base.
    final scores = <String, double>{};
    for (final def in LouLexicon.services) {
      final key = _k(def.slug);
      if (!bySlug.containsKey(key)) continue;
      var s = 0.0;
      for (final k in def.keywords) {
        if (LouText.matches(normalized, tokens, k)) s += k.contains(' ') ? 1.5 : 1.0;
      }
      if (s > 0) scores[key] = s;
    }
    // Un métier s'efface devant un métier prioritaire détecté en même temps.
    for (final def in LouLexicon.services) {
      if (scores.containsKey(_k(def.slug)) && def.yieldsTo.map(_k).any(scores.containsKey)) {
        scores.remove(_k(def.slug));
      }
    }

    // 2. Catégories de la base absentes du lexique : correspondance par nom.
    for (final c in categories) {
      final slug = LouText.normalize(c.slug);
      if (slug == 'autres') continue; // catégorie générique : jamais déduite d'un mot
      if (scores.containsKey(slug) || LouLexicon.services.any((d) => _k(d.slug) == slug)) continue;
      final words = LouText.tokens(LouText.normalize(c.nom)).where((w) => w.length >= 5);
      if (words.any((w) => LouText.matches(normalized, tokens, w))) scores[slug] = 1.0;
    }

    LouServiceMatch toMatch(String slug, double s) =>
        LouServiceMatch(bySlug[slug]!, _def(slug), s);

    if (scores.isNotEmpty) {
      final ranked = scores.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      final top = ranked.first;
      if (ranked.length > 1 && ranked[1].value == top.value) {
        return LouServiceAnalysis(
          options: ranked.where((e) => e.value == top.value).take(3).map((e) => toMatch(e.key, e.value)).toList(),
        );
      }
      return LouServiceAnalysis(best: toMatch(top.key, top.value));
    }

    // 3. Besoin vague (« j'ai une panne ») : proposer les métiers possibles.
    for (final entry in LouLexicon.vague.entries) {
      if (!LouText.matches(normalized, tokens, entry.key)) continue;
      final opts = entry.value.map(_k).where(bySlug.containsKey).map((s) => toMatch(s, 0)).toList();
      if (opts.length > 1) {
        return LouServiceAnalysis(options: opts, question: LouLexicon.vagueQuestion[entry.key]);
      }
      if (opts.length == 1) return LouServiceAnalysis(best: opts.first);
    }
    return LouServiceAnalysis.none;
  }

  /// Choix parmi des options proposées : « le premier », « la 2 », ou un mot du métier.
  LouServiceMatch? pickOption(String normalized, List<String> tokens, List<LouServiceMatch> options) {
    const ordinals = {
      0: ['premier', 'premiere', '1', 'un'],
      1: ['deuxieme', 'second', 'seconde', '2', 'deux'],
      2: ['troisieme', '3', 'trois'],
    };
    for (final e in ordinals.entries) {
      if (e.key < options.length && e.value.any((w) => tokens.length <= 3 && tokens.contains(w))) {
        return options[e.key];
      }
    }
    for (final o in options) {
      final words = [
        ...LouText.tokens(LouText.normalize(o.category.nom)).where((w) => w.length >= 4),
        ...?o.def?.keywords,
      ];
      if (words.any((w) => LouText.matches(normalized, tokens, w))) return o;
    }
    return null;
  }

  static LouServiceDef? _def(String slug) {
    for (final d in LouLexicon.services) {
      if (_k(d.slug) == slug) return d;
    }
    return null;
  }

  /// Définition lexicale d'une catégorie connue (pour la recherche en base).
  static LouServiceMatch matchFor(LouCategory c) =>
      LouServiceMatch(c, _def(LouText.normalize(c.slug)), 1);
}

String _k(String slug) => LouText.normalize(slug);
