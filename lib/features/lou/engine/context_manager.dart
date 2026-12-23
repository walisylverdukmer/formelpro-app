import '../models/lou_context.dart';
import '../models/lou_pro.dart';
import 'service_matcher.dart';

/// Lieu compris par Lou. [ville] sert de repli quand personne n'est
/// inscrit dans la commune ou le quartier demandés.
class LouPlace {
  final String label;
  final String? ville;
  final String? pays;

  /// « Peu importe » : recherche dans tout le pays.
  final bool anywhere;

  const LouPlace(this.label, {this.ville, this.pays, this.anywhere = false});
  static const everywhere = LouPlace('tout le pays', anywhere: true);
}

/// Ce qu'attend Lou en réponse à sa dernière question.
enum LouPending { none, service, clarifyService, place, role, pays, profileField }

/// Objectif en cours dans la conversation.
enum LouGoal { none, search, signup, profile }

/// Contexte d'une conversation : ce que l'utilisateur a déjà dit, pour ne
/// pas le redemander. Vit uniquement en mémoire, le temps de la session.
class LouConversationContext {
  LouGoal goal = LouGoal.none;
  LouPending pending = LouPending.none;

  // Besoin
  LouServiceMatch? service;
  List<LouServiceMatch> serviceOptions = const [];
  LouPlace? place;
  bool urgent = false;

  /// Description du besoin, dans les mots de l'utilisateur.
  String? besoin;

  // Inscription / profil (uniquement ce que l'utilisateur a écrit)
  String? role;
  String? pays;
  String? email;
  String? prenom;
  String? nomComplet;
  String? metier;

  // Recherche
  List<LouPro> lastResults = const [];
  int lastTotal = 0;

  /// Nombre de fois où une même question a été posée (anti-boucle).
  final Map<LouPending, int> asked = {};

  void ask(LouPending p) {
    pending = p;
    asked[p] = (asked[p] ?? 0) + 1;
  }

  bool askedTwice(LouPending p) => (asked[p] ?? 0) >= 2;

  void setService(LouServiceMatch m, {String? besoinText}) {
    final changed = service?.category.id != m.category.id;
    service = m;
    serviceOptions = const [];
    if (changed) {
      lastResults = const [];
      if (besoinText != null) besoin = besoinText;
    }
  }

  void clear() {
    goal = LouGoal.none;
    pending = LouPending.none;
    service = null;
    serviceOptions = const [];
    place = null;
    urgent = false;
    besoin = null;
    role = null;
    pays = null;
    email = null;
    prenom = null;
    nomComplet = null;
    metier = null;
    lastResults = const [];
    lastTotal = 0;
    asked.clear();
  }
}

/// Lieu tiré du profil de l'utilisateur connecté (commune, sinon ville).
extension LouHomePlace on LouUserContext {
  LouPlace? get homePlace {
    final v = ville;
    final c = commune;
    if (c != null) return LouPlace(c, ville: v, pays: pays);
    if (v != null) return LouPlace(v, ville: v, pays: pays);
    return null;
  }
}
