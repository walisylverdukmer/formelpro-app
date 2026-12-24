import '../models/lou_context.dart';
import 'context_manager.dart';
import 'lou_lexicon.dart';
import 'lou_text.dart';
import 'service_matcher.dart';

enum LouIntent {
  greeting, thanks, bye, about, pricing, restart, help,
  navigate, signup, login, password, explainFields,
  prepareRequest, seeResults, updateProfile,
  yes, no, findService, provideInfo, unknown,
}

/// Ce que Lou a compris d'un message.
class LouAnalysis {
  final String text;
  final String normalized;
  final List<String> tokens;
  final LouIntent intent;
  final LouServiceAnalysis service;
  final LouPlace? place;
  final bool urgent;
  final String? email;
  final String? prenom;
  final String? nomComplet;
  final String? role;
  final String? pays;
  final String? page;
  final bool? disponible;

  const LouAnalysis({
    required this.text,
    required this.normalized,
    required this.tokens,
    required this.intent,
    this.service = LouServiceAnalysis.none,
    this.place,
    this.urgent = false,
    this.email,
    this.prenom,
    this.nomComplet,
    this.role,
    this.pays,
    this.page,
    this.disponible,
  });

  bool get hasInfo =>
      service.found || service.isAmbiguous || place != null || urgent || email != null ||
      prenom != null || role != null || pays != null;
}

/// Identifie l'intention et extrait les informations utiles d'un message.
/// Déterministe, sans appel réseau : fonctionne hors connexion.
class IntentEngine {
  final ServiceMatcher matcher;
  const IntentEngine([this.matcher = const ServiceMatcher()]);

  static final _email = RegExp(r'[\w.+\-]{1,64}@[\w\-]{1,63}(\.[\w\-]{1,63})+');
  static final _name = RegExp(
      r"(?:je m'?\s?appelle|mon nom (?:c'est|est)|moi c'est|je suis monsieur|je suis madame)\s+([A-Za-zÀ-ÿ'\-]+(?:\s+[A-Za-zÀ-ÿ'\-]+){0,2})",
      caseSensitive: false);

  LouAnalysis analyze(String text, List<LouCategory> categories) {
    final n = LouText.normalize(text);
    final t = LouText.tokens(n);
    bool has(List<String> k) => LouText.any(n, t, k);

    final service = matcher.analyze(n, t, categories);
    final place = _place(n, t);
    final email = _email.firstMatch(text)?.group(0);
    final nameMatch = _name.firstMatch(text);
    String? nomComplet = nameMatch?.group(1)?.trim();
    if (nomComplet != null && _stopNames.contains(LouText.normalize(nomComplet.split(' ').first))) {
      nomComplet = null;
    }
    final prenom = nomComplet?.split(RegExp(r'\s+')).first;

    String? role;
    if (has(['je propose', 'proposer mes services', 'devenir prestataire', 'devenir professionnel', 'je suis professionnel',
        'je suis artisan', 'trouver des clients', 'trouver du travail', 'je veux travailler', 'offrir mes services', 'je suis technicien'])) {
      role = 'technicien';
    } else if (has(['je cherche un service', 'je cherche quelqu', 'je suis client', 'j ai besoin', 'je cherche un professionnel'])) {
      role = 'client';
    } else if (service.found && _jobAfterJeSuis.hasMatch(n)) {
      role = 'technicien'; // « je suis plombier »
    }

    String? pays;
    if (has(['cote d ivoire', 'ivoire', 'ivoirien'])) pays = 'CIV';
    if (has(['cameroun', 'camerounais'])) pays = 'CMR';
    pays ??= place?.pays;

    bool? disponible;
    if (has(['indisponible', 'pas disponible', 'plus disponible', 'occupe'])) {
      disponible = false;
    } else if (has(['disponible', 'je suis libre'])) {
      disponible = true;
    }

    final intent = _intent(n, t, has, service, place, email, nomComplet, role, pays);
    return LouAnalysis(
      text: text.trim(),
      normalized: n,
      tokens: t,
      intent: intent.$1,
      page: intent.$2,
      service: service,
      place: place,
      urgent: has(LouLexicon.urgent),
      email: email,
      prenom: prenom,
      nomComplet: nomComplet,
      role: role,
      pays: pays,
      disponible: disponible,
    );
  }

  /// « je suis plombier », « je suis une ménagère » : un nom de métier, pas un état.
  static final _jobAfterJeSuis = RegExp(r'\bje suis (?:un |une )?\w*(?:ier|iere|ien|ienne|eur|euse|iste|macon|menagere|peintre)\b');

  static const _stopNames = {'pas', 'un', 'une', 'le', 'la', 'plombier', 'client'};

  (LouIntent, String?) _intent(String n, List<String> t, bool Function(List<String>) has,
      LouServiceAnalysis service, LouPlace? place, String? email, String? name, String? role, String? pays) {
    if (has(['nouvelle conversation', 'recommencer', 'on recommence', 'reset'])) return (LouIntent.restart, null);

    // « Préparer ma demande » avant la page « ma demande » (suivi).
    if (has(['preparer ma demande', 'preparer une demande', 'faire une demande', 'envoyer une demande', 'envoyer ma demande'])) {
      return (LouIntent.prepareRequest, null);
    }

    // Navigation explicite
    if (has(['mot de passe', 'mdp', 'password'])) return (LouIntent.password, null);
    if (has(['notification', 'notifs'])) return (LouIntent.navigate, 'notifications');
    if (has(['mes messages', 'messagerie', 'mes discussions', 'mes conversations', 'ou sont mes message'])) {
      return (LouIntent.navigate, 'messages');
    }
    if (has(['mes demandes', 'ma demande', 'suivi', 'mes interventions', 'mes missions', 'mes commandes'])) {
      return (LouIntent.navigate, 'suivi');
    }
    if (has(['mes paiements', 'mes transactions', 'historique des paiements', 'mes factures'])) {
      return (LouIntent.navigate, 'paiements');
    }
    if (has(['mes documents', 'verification', 'piece d identite', 'verifier mon identite'])) {
      return (LouIntent.navigate, 'verification_documents');
    }
    final profilWord = has(['mon profil', 'mes informations', 'mes infos', 'mon compte']);
    final editWord = has(['modifier', 'changer', 'mettre a jour', 'editer', 'corriger']);
    if (profilWord && place == null && editWord) return (LouIntent.navigate, 'modifier_profil');
    if (profilWord && !editWord && !has(['creer', 'ouvrir un compte'])) return (LouIntent.navigate, 'profil');

    // Modification ciblée du profil : « change ma commune en Cocody », « je suis indisponible »
    if ((editWord || has(['j habite maintenant', 'j ai demenage', 'desormais'])) && place != null) {
      return (LouIntent.updateProfile, null);
    }
    if (has(['je suis disponible', 'je suis indisponible', 'je ne suis plus disponible', 'je suis occupe', 'me rendre disponible'])) {
      return (LouIntent.updateProfile, null);
    }

    // Compte
    if (has(['a quoi sert', 'que mettre', 'quoi mettre', 'chaque champ', 'quel champ', 'les champs'])) {
      return (LouIntent.explainFields, null);
    }
    if (has(['inscrire', 'inscription', 'creer un compte', 'creer mon compte', 'ouvrir un compte', 'enregistrer']) ||
        role == 'technicien') {
      return (LouIntent.signup, null);
    }
    if (has(['me connecter', 'connexion', 'se connecter', 'login', 'm identifier'])) return (LouIntent.login, null);

    // Demande
    if (has(['preparer ma demande', 'preparer une demande', 'faire une demande', 'envoyer une demande', 'contacter', 'reserver', 'commander'])) {
      return (LouIntent.prepareRequest, null);
    }
    if (has(['voir les profils', 'voir tous', 'voir la liste', 'montre', 'affiche', 'voir les professionnels', 'voir plus'])) {
      return (LouIntent.seeResults, null);
    }

    if (service.found || service.isAmbiguous) return (LouIntent.findService, null);

    // Conversation
    if (has(['combien', 'prix', 'tarif', 'cout', 'gratuit', 'payant'])) return (LouIntent.pricing, null);
    if (has(['c est quoi', 'qu est ce que', 'comment ca marche', 'comment fonctionne', 'a quoi sert ongere', 'qui es tu', 'tu es qui'])) {
      return (LouIntent.about, null);
    }
    if (has(['chercher', 'rechercher', 'trouver', 'besoin d un', 'besoin de quelqu', 'professionnel', 'technicien', 'artisan'])) {
      return (LouIntent.findService, null);
    }
    if (t.length <= 4 && has(['oui', 'ouais', 'ok', 'd accord', 'daccord', 'volontiers', 'parfait', 'exactement', 'yes'])) {
      return (LouIntent.yes, null);
    }
    if (t.length <= 4 && has(['non', 'pas maintenant', 'plus tard', 'laisse tomber', 'annule'])) return (LouIntent.no, null);
    if (has(['merci', 'thanks', 'super', 'genial'])) return (LouIntent.thanks, null);
    if (has(['au revoir', 'bye', 'a plus', 'bonne journee', 'bonne soiree'])) return (LouIntent.bye, null);
    if (has(['bonjour', 'bonsoir', 'salut', 'hello', 'coucou', 'bjr', 'slt'])) return (LouIntent.greeting, null);
    if (has(['aide', 'aider', 'help', 'que sais tu faire', 'que peux tu faire'])) return (LouIntent.help, null);

    if (place != null || email != null || name != null || role != null || pays != null || has(LouLexicon.urgent)) {
      return (LouIntent.provideInfo, null);
    }
    return (LouIntent.unknown, null);
  }

  /// Lieu connu (expressions de plusieurs mots d'abord), ou « peu importe ».
  LouPlace? _place(String n, List<String> t) {
    if (LouText.any(n, t, LouLexicon.anywhere)) return LouPlace.everywhere;
    final keys = LouLexicon.places.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
    for (final k in keys) {
      final hit = k.contains(' ') ? n.contains(k) : t.any((w) => w == k || (k.length >= 6 && LouText.distance(w, k) <= 1));
      if (hit) {
        final p = LouLexicon.places[k]!;
        return LouPlace(p.$1, ville: p.$2, pays: p.$3);
      }
    }
    return null;
  }

  /// Réponse libre à « Dans quelle commune ? » quand le lieu n'est pas connu
  /// du lexique : on garde les mots de l'utilisateur (quartier, village…).
  LouPlace? freePlace(LouAnalysis a, String userPays) {
    if (a.tokens.isEmpty || a.tokens.length > 4 || a.service.found) return null;
    var label = a.text.replaceAll(RegExp(r"^(à|a|au|sur|vers|dans|en|du côté de|c'est)\s+", caseSensitive: false), '').trim();
    label = label.replaceAll(RegExp(r'[.!?]+$'), '').trim();
    if (label.length < 2 || label.length > 40) return null;
    return LouPlace(label[0].toUpperCase() + label.substring(1), pays: userPays);
  }
}
