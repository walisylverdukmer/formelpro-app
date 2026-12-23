import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/lou_context.dart';
import '../models/lou_pro.dart';
import 'context_manager.dart';
import 'lou_text.dart';
import 'service_matcher.dart';

/// Niveau auquel les résultats ont été trouvés.
enum LouSearchScope { place, city, country }

class LouSearchResult {
  final List<LouPro> pros;
  final LouSearchScope scope;

  /// Nombre total de professionnels du métier dans le pays.
  final int countryTotal;

  const LouSearchResult(this.pros, this.scope, this.countryTotal);
  bool get isEmpty => pros.isEmpty;
}

/// Source de données des professionnels (abstraite pour les tests).
abstract class LouProSource {
  /// Professionnels d'un métier dans un pays (au plus 50).
  Future<List<Map<String, dynamic>>> fetchPros(LouServiceMatch service, String pays);

  /// Métiers valides de la base.
  Future<List<LouCategory>> fetchCategories();
}

/// Requêtes Supabase. Respecte la RLS (session de l'utilisateur ou anon),
/// ne met jamais de texte saisi dans un filtre, limite les volumes.
class SupabaseProSource implements LouProSource {
  static const _cols =
      'id, prenom, nom_complet, metier_personnalise, savoir_faire, photo_profil_url, score_global, '
      'note_moyenne, total_transactions, ville, commune, quartier, disponible, is_premium, premium_level, '
      'est_en_ligne, telephone, is_identite_verifiee, latitude, longitude, competences';

  SupabaseProSource([this._client]);

  final SupabaseClient? _client;
  SupabaseClient get _db => _client ?? Supabase.instance.client;

  @override
  Future<List<Map<String, dynamic>>> fetchPros(LouServiceMatch s, String pays) async {
    // Rattachement au métier : catégorie, table de liaison, ou intitulé du métier.
    final links = await _db
        .from('technicien_categories')
        .select('technicien_id')
        .eq('categorie_id', s.category.id)
        .limit(50);
    final ids = links.map((l) => l['technicien_id']?.toString()).whereType<String>().toList();
    final conditions = <String>[
      'categorie_id.eq.${s.category.id}',
      if (ids.isNotEmpty) 'id.in.(${ids.join(',')})',
      for (final term in s.dbTerms) ...[
        'metier_personnalise.ilike.%$term%',
        'savoir_faire.ilike.%$term%',
      ],
    ];
    final rows = await _db
        .from('utilisateurs')
        .select(_cols)
        .eq('role', 'technicien')
        .eq('pays', pays)
        .or(conditions.join(','))
        .order('is_premium', ascending: false)
        .order('est_en_ligne', ascending: false)
        .order('score_global', ascending: false)
        .limit(50);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<LouCategory>> fetchCategories() async {
    final rows = await _db
        .from('categories_services')
        .select('id, nom, slug')
        .eq('est_valide', true)
        .order('ordre_affichage')
        .limit(80);
    return rows.map(LouCategory.fromJson).whereType<LouCategory>().toList();
  }
}

/// Recherche de professionnels avec repli géographique honnête :
/// quartier/commune → ville → pays. Cache court pour éviter les requêtes
/// répétées pendant une même conversation.
class PlatformSearch {
  final LouProSource source;
  final Duration cacheTtl;
  final DateTime Function() clock;

  PlatformSearch({LouProSource? source, this.cacheTtl = const Duration(minutes: 2), DateTime Function()? clock})
      : source = source ?? SupabaseProSource(),
        clock = clock ?? DateTime.now;

  final Map<String, (DateTime, List<Map<String, dynamic>>)> _cache = {};

  Future<LouSearchResult> search(LouServiceMatch service, String pays, LouPlace? place) async {
    final key = '${service.category.id}|$pays';
    final hit = _cache[key];
    List<Map<String, dynamic>> rows;
    if (hit != null && clock().difference(hit.$1) < cacheTtl) {
      rows = hit.$2;
    } else {
      rows = await source.fetchPros(service, pays);
      _cache[key] = (clock(), rows);
      if (_cache.length > 30) _cache.remove(_cache.keys.first);
    }
    final pros = rows.map(LouPro.new).toList();

    if (place == null || place.anywhere) return LouSearchResult(pros, LouSearchScope.country, pros.length);

    final inPlace = pros.where((p) => _at(p, place.label)).toList();
    if (inPlace.isNotEmpty) return LouSearchResult(inPlace, LouSearchScope.place, pros.length);
    final ville = place.ville;
    if (ville != null && LouText.normalize(ville) != LouText.normalize(place.label)) {
      final inCity = pros.where((p) => _at(p, ville)).toList();
      if (inCity.isNotEmpty) return LouSearchResult(inCity, LouSearchScope.city, pros.length);
    }
    return LouSearchResult(pros, LouSearchScope.country, pros.length);
  }

  static bool _at(LouPro p, String lieu) {
    final target = LouText.normalize(lieu);
    if (target.isEmpty) return false;
    for (final k in const ['quartier', 'commune', 'ville']) {
      final v = p.raw[k];
      if (v is String && LouText.normalize(v).contains(target)) return true;
    }
    return false;
  }

  Future<List<LouCategory>> categories() async {
    try {
      return await source.fetchCategories();
    } catch (e) {
      debugPrint('[Lou] catégories indisponibles : $e');
      return const [];
    }
  }

  void clearCache() => _cache.clear();
}
