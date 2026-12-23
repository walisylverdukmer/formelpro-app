import 'dart:ui' show Color;

/// Ce que l'application sait de l'utilisateur, pour adapter Lou côté client.
/// Le serveur ne s'y fie jamais : il revérifie la session lui-même.
class LouUserContext {
  final bool connected;
  final String? uid;
  final String role; // 'client' | 'technicien'
  final String pays; // 'CIV' | 'CMR'
  final bool profilComplet;
  final String? prenom;

  const LouUserContext({
    required this.connected,
    this.uid,
    this.role = 'client',
    this.pays = 'CIV',
    this.profilComplet = false,
    this.prenom,
  });

  static const visitor = LouUserContext(connected: false);

  bool get isTechnicien => role == 'technicien';

  Color get accent =>
      pays == 'CMR' ? const Color(0xFFCE1126) : const Color(0xFFE67E22);

  static LouUserContext fromProfile(String uid, Map<String, dynamic>? p) {
    final role = p?['role'];
    final pays = p?['pays'];
    final prenom = p?['prenom'];
    return LouUserContext(
      connected: true,
      uid: uid,
      role: role == 'technicien' ? 'technicien' : 'client',
      pays: pays == 'CMR' ? 'CMR' : 'CIV',
      profilComplet: p?['a_complete_profil'] == true,
      prenom: prenom is String && prenom.trim().isNotEmpty ? prenom.trim() : null,
    );
  }
}

/// Métier/service présent dans la table categories_services.
class LouCategory {
  final String id;
  final String nom;
  final String slug;

  const LouCategory({required this.id, required this.nom, required this.slug});

  static LouCategory? fromJson(Map<String, dynamic> j) {
    final id = j['id'];
    final nom = j['nom'];
    if (id == null || nom is! String) return null;
    final slug = j['slug'];
    return LouCategory(id: id.toString(), nom: nom, slug: slug is String ? slug : '');
  }
}
