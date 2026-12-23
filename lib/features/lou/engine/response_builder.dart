import '../models/lou_action.dart';
import '../models/lou_context.dart';
import '../models/lou_reply.dart';
import 'context_manager.dart';
import 'platform_search.dart';
import 'service_matcher.dart';

/// Formulations de Lou : phrases courtes, une seule question à la fois,
/// vocabulaire simple (pas de « prestataire » ni « demandeur »).
class ResponseBuilder {
  const ResponseBuilder();

  static String paysNom(String pays) => pays == 'CMR' ? 'au Cameroun' : "en Côte d'Ivoire";

  LouReply welcome(LouUserContext u) {
    if (!u.connected) {
      return const LouReply(
        text: "Bonjour, je suis Lou ! Je vous aide à trouver le bon professionnel "
            "ou à créer votre compte. De quoi avez-vous besoin aujourd'hui ?",
        suggestions: ['Mon robinet fuit', 'Une bouteille de gaz', 'Je veux proposer mes services', 'Créer un compte'],
      );
    }
    final hi = u.prenom != null ? 'Bonjour ${u.prenom} !' : 'Bonjour !';
    if (!u.profilComplet) {
      return LouReply(
        text: '$hi Il reste quelques informations pour terminer votre inscription. Je peux vous guider ?',
        suggestions: const ['Oui, guide-moi', 'À quoi sert chaque champ ?'],
      );
    }
    if (u.isTechnicien) {
      return LouReply(
        text: '$hi Que puis-je faire pour vous ?',
        suggestions: const ['Voir mes missions', 'Je suis disponible', 'Vérifier mes documents', 'Mes messages'],
      );
    }
    return LouReply(
      text: "$hi De quoi avez-vous besoin aujourd'hui ?",
      suggestions: const ["Je n'ai plus de courant", 'Une bouteille de gaz', 'Voir mes demandes', 'Mes messages'],
    );
  }

  LouReply askService() => const LouReply(
        text: 'Bien sûr ! Quel professionnel cherchez-vous ?',
        suggestions: ['Un plombier', 'Un électricien', 'Livraison de gaz', 'Un mécanicien'],
      );

  LouReply clarify(List<LouServiceMatch> options, String? question) => LouReply(
        text: question ??
            'Pour bien vous orienter : vous cherchez ${options.map((o) => o.phrase).join(', ou ')} ?',
        suggestions: [for (final o in options) o.category.nom],
      );

  LouReply askPlace(LouServiceMatch s, {required bool again}) => LouReply(
        text: again
            ? 'Indiquez-moi votre ville, commune ou quartier (ou « peu importe »).'
            : 'Vous cherchez ${s.phrase}. Dans quelle commune ou quel quartier ?',
        suggestions: const ['Peu importe'],
      );

  LouReply askPays() => const LouReply(
        text: "Vous êtes en Côte d'Ivoire ou au Cameroun ?",
        suggestions: ["Côte d'Ivoire", 'Cameroun'],
      );

  LouReply results(LouServiceMatch s, LouPlace? place, LouSearchResult r, String pays, LouUserContext u, bool urgent) {
    final nom = '« ${s.category.nom} »';
    final n = r.pros.length;
    final pros = n > 1 ? '$n professionnels' : 'un professionnel';
    if (r.countryTotal == 0) {
      return LouReply(
        text: "Aucun professionnel $nom n'est encore inscrit ${paysNom(pays)}. Voulez-vous chercher un autre métier ?",
        suggestions: const ['Autre besoin', 'Homme à tout faire'],
      );
    }
    final String text;
    if (place == null || place.anywhere) {
      text = "J'ai trouvé $pros $nom ${paysNom(pays)}.";
    } else if (r.scope == LouSearchScope.place) {
      text = "J'ai trouvé $pros $nom à ${place.label}.";
    } else if (r.scope == LouSearchScope.city) {
      text = "Personne n'est encore inscrit à ${place.label} pour ce métier, mais j'ai trouvé $pros à ${place.ville}.";
    } else {
      text = "Personne n'est encore inscrit à ${place.label} pour ce métier. Voici $pros ${paysNom(pays)}.";
    }
    final suffix = urgent ? ' Les professionnels en ligne sont affichés en premier.' : '';
    final client = u.connected && !u.isTechnicien;
    return LouReply(
      text: '$text$suffix Touchez un profil pour le voir.',
      pros: r.pros.take(3).toList(),
      action: LouAction(
        type: 'search_service',
        params: {'categorie_id': s.category.id, 'categorie_nom': s.category.nom},
        label: n > 3 ? 'Voir les $n professionnels' : 'Ouvrir la liste',
      ),
      suggestions: client
          ? const ['Préparer ma demande', 'Autre quartier', 'Autre besoin']
          : u.connected
              ? const ['Autre quartier', 'Autre besoin']
              : const ['Créer mon compte', 'Autre quartier', 'Autre besoin'],
    );
  }

  LouReply searchFailed() => const LouReply(
        text: "Je n'arrive pas à consulter la liste des professionnels pour le moment. "
            'Vérifiez votre connexion puis réessayez.',
        suggestions: ['Réessayer la recherche'],
      );

  LouReply needAccount(String what) => LouReply(
        text: 'Pour $what, il faut un compte. Vous en avez déjà un ?',
        suggestions: const ['Me connecter', 'Créer un compte'],
        action: const LouAction(type: 'open_page', params: {'page': 'connexion'}, label: 'Se connecter'),
      );

  LouReply explainFields(bool tech) => LouReply(
        text: "Voici l'inscription en bref : un e-mail et un mot de passe (6 caractères minimum), "
            'puis votre prénom, votre nom, votre ville, commune et quartier pour être trouvé près de chez vous'
            "${tech ? ". Comme professionnel, ajoutez votre métier, votre savoir-faire et une pièce d'identité "
                "(elle sert à vérifier votre compte, elle n'est pas affichée)" : ''}. "
            'Je ne vous demanderai jamais votre mot de passe.',
        suggestions: const ['Créer mon compte', 'Autre question'],
      );

  LouReply about() => const LouReply(
        text: 'OnGère vous met en relation avec des professionnels de confiance près de chez vous : '
            'plombiers, électriciens, livraison de gaz, ménage, mécanique… '
            'Vous choisissez un profil, puis vous discutez directement avec lui dans la messagerie.',
        suggestions: ['Trouver un professionnel', 'Proposer mes services'],
      );

  LouReply pricing() => const LouReply(
        text: "Chaque professionnel fixe son tarif selon le travail. Vous en discutez avec lui dans la "
            "messagerie avant d'accepter quoi que ce soit. Je ne peux pas vous donner de prix à sa place.",
        suggestions: ['Trouver un professionnel'],
      );

  LouReply help(LouUserContext u) => LouReply(
        text: 'Je peux trouver un professionnel près de chez vous, vous guider dans l\'application'
            '${u.connected ? ', préparer votre demande ou mettre à jour votre profil' : ' ou vous aider à créer votre compte'}. '
            'Dites-moi simplement ce dont vous avez besoin.',
        suggestions: const ['Mon robinet fuit', 'Où sont mes messages ?'],
      );

  LouReply notUnderstood(LouConversationContext ctx) => LouReply(
        text: ctx.service != null
            ? "Je n'ai pas bien compris. On continue avec ${ctx.service!.phrase}, ou vous cherchez autre chose ?"
            : "Je n'ai pas bien compris. Pouvez-vous me dire ce dont vous avez besoin, par exemple « mon robinet fuit » ?",
        suggestions: ctx.service != null
            ? const ['Voir les professionnels', 'Autre besoin']
            : const ['Trouver un professionnel', 'Créer un compte', 'Où sont mes messages ?'],
        understood: false,
      );
}
