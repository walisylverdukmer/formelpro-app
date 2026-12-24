/// Professionnel réellement trouvé dans la base (table utilisateurs).
/// Seuls les champs présents en base sont affichés : rien n'est déduit.
class LouPro {
  /// Ligne brute, transmise telle quelle à la fiche existante.
  final Map<String, dynamic> raw;

  const LouPro(this.raw);

  String get id => raw['id']?.toString() ?? '';

  String get nom {
    final n = raw['nom_complet'];
    if (n is String && n.trim().isNotEmpty) return n.trim();
    final p = raw['prenom'];
    if (p is String && p.trim().isNotEmpty) return p.trim();
    return 'Professionnel';
  }

  String? get metier => _str('metier_personnalise');

  /// Ville, et commune/quartier si renseignés.
  String? get lieu {
    final parts = [_str('quartier'), _str('commune'), _str('ville')].whereType<String>().toList();
    return parts.isEmpty ? null : parts.toSet().join(', ');
  }

  double? get note {
    final n = raw['note_moyenne'];
    if (n is num && n > 0) return n.toDouble();
    return null;
  }

  bool get enLigne => raw['est_en_ligne'] == true;
  bool get disponible => raw['disponible'] == true;
  bool get verifie => raw['is_identite_verifiee'] == true;

  String? _str(String k) {
    final v = raw[k];
    return v is String && v.trim().isNotEmpty ? v.trim() : null;
  }
}
