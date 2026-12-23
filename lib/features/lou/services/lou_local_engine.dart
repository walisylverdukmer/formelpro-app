import '../models/lou_action.dart';
import '../models/lou_context.dart';
import '../models/lou_reply.dart';
import 'lou_text.dart';

/// Mode simplifié de Lou, sans IA : utilisé quand le serveur ou Gemini ne
/// répond pas. Reconnaît les besoins courants et la navigation, à partir des
/// métiers réellement présents en base. Ne collecte aucune donnée personnelle.
class LouLocalEngine {
  const LouLocalEngine();

  /// Indices de métier → mots-clés. L'indice est cherché dans le slug puis
  /// dans le nom de la catégorie en base (insensible aux accents).
  static const Map<String, List<String>> _services = {
    'gaz': ['gaz', 'bouteille', 'butane'],
    'plomberie': ['plombier', 'plomberie', 'robinet', 'fuite', 'fuit', 'tuyau', 'lavabo', 'evier', 'toilette', 'wc', 'douche', 'canalisation', 'chasse d eau', 'bouche'],
    'electricite': ['electricien', 'electricite', 'courant', 'disjoncteur', 'prise', 'ampoule', 'lumiere', 'cable', 'compteur', 'court circuit'],
    'climatisation': ['climatisation', 'climatiseur', 'clim', 'frigo', 'refrigerateur', 'congelateur'],
    'mecanique': ['mecanicien', 'mecanique', 'voiture', 'moto', 'garage', 'pneu', 'vidange', 'demarre'],
    'peinture': ['peinture', 'peindre', 'peintre', 'repeindre'],
    'maconnerie': ['macon', 'maconnerie', 'carrelage', 'ciment', 'beton', 'fissure'],
    'menuiserie': ['menuisier', 'menuiserie', 'meuble', 'armoire', 'placard'],
    'serrurerie': ['serrurier', 'serrure', 'verrou', 'cadenas', 'enferme'],
    'soudure': ['soudeur', 'soudure', 'portail', 'ferronnerie', 'grille'],
    'repassage': ['repassage', 'repasser'],
    'lessive': ['lessive', 'linge'],
    'nettoyage': ['nettoyage', 'desinfection', 'canape'],
    'menage': ['menage', 'menagere', 'servante', 'domestique', 'nounou'],
    'livraison': ['livraison', 'livrer', 'colis', 'coursier', 'course', 'commission', 'envoyer un'],
    'traiteur': ['traiteur', 'buffet', 'cocktail'],
    'cuisinier': ['cuisinier', 'cuisine'],
    'animateur': ['animateur', 'ceremonie', 'maitre de ceremonie'],
    'tout faire': ['bricolage', 'bricoler', 'montage', 'monter un', 'homme a tout faire'],
  };

  static const Map<String, String> _jobPhrase = {
    'gaz': 'une livraison de gaz',
    'plomberie': 'un plombier',
    'electricite': 'un électricien',
    'climatisation': 'un frigoriste',
    'mecanique': 'un mécanicien',
    'peinture': 'un peintre',
    'maconnerie': 'un maçon',
    'menuiserie': 'un menuisier',
    'serrurerie': 'un serrurier',
    'soudure': 'un soudeur',
    'livraison': 'un coursier',
    'menage': 'une aide ménagère',
  };

  LouReply? answer(String input, LouUserContext user, List<LouCategory> categories) {
    final n = LouText.normalize(input);
    if (n.isEmpty) return null;
    final t = LouText.tokens(n);
    bool has(List<String> k) => LouText.any(n, t, k);

    // 1. Navigation (prioritaire : « mes messages », « mon profil »…)
    if (has(['mot de passe', 'mdp', 'password'])) {
      return _page('mot_de_passe', "Je vous ouvre la page pour recevoir un lien de réinitialisation par e-mail.",
          'Réinitialiser mon mot de passe');
    }
    if (has(['notification', 'notifs', 'alerte'])) {
      return _auth(user, 'notifications', 'Voici vos notifications.', 'Voir mes notifications');
    }
    if (has(['message', 'messagerie', 'discussion', 'conversation'])) {
      return _auth(user, 'messages', 'Je vous ouvre vos messages.', 'Ouvrir mes messages');
    }
    if (has(['mes demandes', 'ma demande', 'suivi', 'mes interventions', 'mes missions', 'missions'])) {
      final page = user.isTechnicien ? 'missions' : 'demandes';
      return _auth(user, page, 'Voici le suivi de vos demandes.',
          user.isTechnicien ? 'Voir mes missions' : 'Voir mes demandes');
    }
    if (has(['profil', 'mes informations', 'mes infos'])) {
      final edit = has(['modifier', 'changer', 'mettre a jour', 'editer', 'corriger']);
      return _auth(user, edit ? 'modifier_profil' : 'profil',
          edit ? 'Je vous ouvre la modification de votre profil.' : 'Voici votre profil.',
          edit ? 'Modifier mon profil' : 'Ouvrir mon profil');
    }

    // 2. Compte
    if (!user.connected) {
      if (has(['proposer mes services', 'devenir prestataire', 'devenir professionnel', 'je suis artisan', 'trouver des clients', 'travailler avec'])) {
        return _signup('technicien', 'Bienvenue ! Créons votre compte professionnel. Quel est votre métier ?');
      }
      if (has(['inscrire', 'inscription', 'creer un compte', 'creer mon compte', 'ouvrir un compte'])) {
        return const LouReply(
          text: 'Avec plaisir ! Vous cherchez un service, ou vous proposez vos services ?',
          suggestions: ['Je cherche un service', 'Je propose mes services'],
          action: LouAction(type: 'start_signup', params: {'role': 'client'}, label: 'Créer mon compte'),
          degraded: true,
        );
      }
      if (has(['connecter', 'connexion', 'login', 'identifier'])) {
        return _page('connexion', 'Je vous ouvre la page de connexion.', 'Se connecter');
      }
    }

    // 3. Besoin de service
    for (final entry in _services.entries) {
      if (!has(entry.value)) continue;
      final cat = _findCategory(entry.key, categories);
      if (cat == null) continue;
      final job = _jobPhrase[entry.key] ?? 'un professionnel « ${cat.nom} »';
      return LouReply(
        text: 'Vous cherchez $job ? Voici les professionnels disponibles près de chez vous.',
        suggestions: user.connected && !user.isTechnicien
            ? const ['Préparer ma demande', "C'est urgent"]
            : const ['Créer mon compte', 'Autre besoin'],
        action: LouAction(
          type: 'search_service',
          params: {'categorie_id': cat.id, 'categorie_nom': cat.nom},
          label: 'Voir les professionnels : ${cat.nom}',
        ),
        degraded: true,
      );
    }

    // 4. Recherche sans métier précis
    if (has(['chercher', 'rechercher', 'trouver', 'professionnel', 'technicien', 'artisan'])) {
      return const LouReply(
        text: 'Bien sûr ! Quel professionnel cherchez-vous ?',
        suggestions: ['Un plombier', 'Un électricien', 'Livraison de gaz', 'Un mécanicien'],
        degraded: true,
      );
    }

    // 5. Salutations
    if (has(['bonjour', 'bonsoir', 'salut', 'hello', 'coucou', 'aide', 'help'])) {
      return LouReply(
        text: user.connected
            ? 'Bonjour${user.prenom != null ? ' ${user.prenom}' : ''} ! De quoi avez-vous besoin aujourd\'hui ?'
            : 'Bonjour ! Je suis Lou. De quoi avez-vous besoin aujourd\'hui ?',
        suggestions: const ['Mon robinet fuit', 'Une bouteille de gaz', "Je n'ai plus de courant"],
        degraded: true,
      );
    }
    return null;
  }

  static LouCategory? _findCategory(String hint, List<LouCategory> cats) {
    for (final c in cats) {
      if (LouText.normalize(c.slug).contains(hint)) return c;
    }
    for (final c in cats) {
      if (LouText.normalize(c.nom).contains(hint)) return c;
    }
    return null;
  }

  static LouReply _page(String page, String text, String label, {bool auth = false}) => LouReply(
        text: text,
        action: LouAction(type: 'open_page', params: {'page': page}, label: label, requiresAuth: auth),
        degraded: true,
      );

  static LouReply _auth(LouUserContext user, String page, String text, String label) {
    if (user.connected) return _page(page, text, label, auth: true);
    return const LouReply(
      text: 'Pour cela, il faut être connecté. Vous avez déjà un compte ?',
      suggestions: ['Me connecter', 'Créer un compte'],
      action: LouAction(type: 'open_page', params: {'page': 'connexion'}, label: 'Se connecter'),
      degraded: true,
    );
  }

  static LouReply _signup(String role, String text) => LouReply(
        text: text,
        action: LouAction(type: 'start_signup', params: {'role': role}, label: 'Créer mon compte professionnel'),
        degraded: true,
      );
}
