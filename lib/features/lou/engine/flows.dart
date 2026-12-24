import '../models/lou_action.dart';
import '../models/lou_context.dart';
import '../models/lou_reply.dart';
import 'context_manager.dart';
import 'intent_engine.dart';
import 'lou_engine.dart';
import 'response_builder.dart';

/// Parcours guidés du moteur interne : inscription, profil, demande,
/// navigation. Chaque étape pose UNE question et réutilise ce qui est déjà
/// connu. Les actions produites passent ensuite par LouActionExecutor
/// (navigation) ou lou-action (modifications, avec confirmation).
class Flows {
  Flows._();

  // ─── Navigation ─────────────────────────────────────────────────────────────

  static LouReply navigate(LouEngine e, LouUserContext u, LouAnalysis a) {
    if (a.intent == LouIntent.password) {
      return _page('mot_de_passe', 'Je vous ouvre la page pour recevoir un lien de réinitialisation par e-mail.',
          'Réinitialiser mon mot de passe');
    }
    if (a.intent == LouIntent.login) {
      if (u.connected) return const LouReply(text: 'Vous êtes déjà connecté. Que puis-je faire pour vous ?');
      return _page('connexion', 'Je vous ouvre la page de connexion.', 'Se connecter');
    }
    var page = a.page ?? 'accueil';
    if (page == 'suivi') page = u.isTechnicien ? 'missions' : 'demandes';
    const labels = {
      'messages': ('Je vous ouvre vos messages.', 'Ouvrir mes messages'),
      'demandes': ('Voici le suivi de vos demandes.', 'Voir mes demandes'),
      'missions': ('Voici vos missions.', 'Voir mes missions'),
      'profil': ('Voici votre profil.', 'Ouvrir mon profil'),
      'modifier_profil': ('Je vous ouvre la modification de votre profil.', 'Modifier mon profil'),
      'notifications': ('Voici vos notifications.', 'Voir mes notifications'),
      'paiements': ('Voici vos paiements.', 'Voir mes paiements'),
      'verification_documents': ('Voici vos documents de vérification.', 'Vérifier mes documents'),
    };
    if (!u.connected) return e.rb.needAccount('accéder à cette page');
    if (page == 'verification_documents' && !u.isTechnicien) {
      return const LouReply(text: 'La vérification des documents concerne les comptes professionnels.');
    }
    final l = labels[page] ?? ('Je vous ramène à l\'accueil.', 'Ouvrir l\'accueil');
    return _page(page, l.$1, l.$2);
  }

  static LouReply _page(String page, String text, String label) => LouReply(
        text: text,
        action: LouAction(type: 'open_page', params: {'page': page}, label: label),
      );

  // ─── Inscription (visiteur) ─────────────────────────────────────────────────

  static LouReply startSignup(LouEngine e, LouUserContext u, LouAnalysis a) {
    if (u.connected) {
      return LouReply(
        text: u.profilComplet
            ? 'Vous avez déjà un compte et vous êtes connecté.'
            : 'Votre compte existe déjà. Terminons votre inscription : je peux vous guider ?',
        suggestions: u.profilComplet ? const [] : const ['Oui, guide-moi'],
      );
    }
    e.ctx.goal = LouGoal.signup;
    return signup(e, u);
  }

  static LouReply signup(LouEngine e, LouUserContext u) {
    final c = e.ctx;
    if (c.role == null) {
      c.ask(LouPending.role);
      return const LouReply(
        text: 'Avec plaisir ! Vous cherchez un service, ou vous proposez vos services ?',
        suggestions: ['Je cherche un service', 'Je propose mes services'],
      );
    }
    if (c.role == 'technicien' && c.metier == null && !c.askedTwice(LouPending.role)) {
      c.ask(LouPending.role); // la réponse « plombier » est captée par _absorb
      return const LouReply(text: 'Très bien ! Quel est votre métier ?', suggestions: ['Plombier', 'Électricien', 'Mécanicien']);
    }
    if (c.pays == null) {
      c.ask(LouPending.pays);
      return e.rb.askPays();
    }
    c.pending = LouPending.none;
    final pro = c.role == 'technicien';
    return LouReply(
      text: '${pro ? 'Parfait${c.metier != null ? ', ${c.metier}' : ''}. ' : 'Parfait. '}'
          'Je vous ouvre la création de compte ${ResponseBuilder.paysNom(c.pays!)}'
          '${c.email != null ? ' avec votre e-mail déjà rempli' : ''}. '
          'Vous choisirez un mot de passe (6 caractères minimum), je ne vous le demanderai jamais.',
      action: LouAction(
        type: 'start_signup',
        params: {'role': c.role, 'pays': c.pays, if (c.email != null) 'email': c.email},
        label: pro ? 'Créer mon compte professionnel' : 'Créer mon compte',
      ),
      suggestions: const ['À quoi sert chaque champ ?'],
    );
  }

  // ─── Fin d'inscription (connecté, profil incomplet) ─────────────────────────

  static LouReply profile(LouEngine e, LouUserContext u) {
    final c = e.ctx;
    c.goal = LouGoal.profile;
    if (c.nomComplet == null && !c.askedTwice(LouPending.profileField)) {
      c.ask(LouPending.profileField);
      return const LouReply(text: 'Comment vous appelez-vous ? Par exemple : « je m\'appelle Awa Koné ».');
    }
    if (c.place == null && !c.askedTwice(LouPending.place)) {
      c.ask(LouPending.place);
      return const LouReply(text: 'Dans quelle ville et quel quartier habitez-vous ?');
    }
    c.pending = LouPending.none;
    final p = c.place;
    final params = <String, dynamic>{
      if (c.prenom != null) 'prenom': c.prenom,
      if (c.nomComplet != null) 'nom_complet': c.nomComplet,
      if (p != null && !p.anywhere) ...{
        'ville': p.ville ?? p.label,
        if (p.ville != null && p.ville != p.label) 'commune': p.label,
      },
    };
    if (params.isEmpty) {
      return const LouReply(text: 'Pas de souci, vous pouvez remplir le formulaire directement. Je reste là si besoin.');
    }
    return LouReply(
      text: 'Merci ! Je remplis le formulaire avec ces informations. Vérifiez-les'
          '${u.isTechnicien ? ', choisissez votre métier et ajoutez votre pièce d\'identité' : ''}, puis validez.',
      action: LouAction(type: 'prefill_profile', params: params, label: 'Préremplir mon profil'),
    );
  }

  static LouReply? profileAnswer(LouEngine e, LouUserContext u, LouAnalysis a) {
    final c = e.ctx;
    if (c.nomComplet == null && a.tokens.isNotEmpty && a.tokens.length <= 4 && a.intent == LouIntent.unknown) {
      final name = a.text.replaceAll(RegExp(r'[.!?,]'), '').trim();
      c.nomComplet = name;
      c.prenom = name.split(RegExp(r'\s+')).first;
    }
    if (c.nomComplet == null) return null;
    return profile(e, u);
  }

  // ─── Modification du profil (connecté) ──────────────────────────────────────

  static LouReply updateProfile(LouEngine e, LouUserContext u, LouAnalysis a) {
    if (!u.connected) return e.rb.needAccount('modifier un profil');
    if (!u.profilComplet) return profile(e, u);
    final params = <String, dynamic>{};
    final p = a.place;
    if (p != null && !p.anywhere) {
      params['commune'] = p.label;
      if (p.ville != null && p.ville != p.label) params['ville'] = p.ville;
    }
    if (u.isTechnicien && a.disponible != null) params['disponible'] = a.disponible;
    if (params.isEmpty) return navigate(e, u, a.copyPage('modifier_profil'));
    return LouReply(
      text: 'Je peux mettre à jour votre profil. Vérifiez puis confirmez.',
      action: LouAction(
        type: 'update_profile',
        params: params,
        label: 'Mettre à jour mon profil',
        requiresAuth: true,
        requiresConfirmation: true,
      ),
    );
  }

  // ─── Préparation d'une demande (client connecté) ────────────────────────────

  static Future<LouReply> prepareRequest(LouEngine e, LouUserContext u) async {
    final c = e.ctx;
    if (u.connected && u.isTechnicien) {
      return const LouReply(text: 'Les demandes sont envoyées par les clients. Je peux vous montrer vos missions ?',
          suggestions: ['Voir mes missions']);
    }
    if (c.service == null) {
      c.goal = LouGoal.search;
      c.ask(LouPending.service);
      return e.rb.askService();
    }
    if (!u.connected) return e.rb.needAccount('envoyer une demande à un professionnel');
    final p = c.place;
    return LouReply(
      text: "Je prépare votre message pour ${c.service!.phrase}. Vous choisirez le professionnel, "
          'et rien ne sera envoyé sans votre accord.',
      action: LouAction(
        type: 'prepare_request',
        params: {
          'categorie_id': c.service!.category.id,
          'categorie_nom': c.service!.category.nom,
          if (c.besoin != null) 'description': c.besoin,
          if (p != null && !p.anywhere) 'commune': p.label,
          if (c.urgent) 'urgent': true,
        },
        label: 'Préparer ma demande',
        requiresAuth: true,
        requiresConfirmation: true,
      ),
    );
  }

  // ─── « Oui » ────────────────────────────────────────────────────────────────

  static Future<LouReply> yes(LouEngine e, LouUserContext u) async {
    final c = e.ctx;
    if (c.goal == LouGoal.profile && u.connected && !u.profilComplet) return profile(e, u);
    if (c.goal == LouGoal.search && c.service != null) return e.runSearch(u);
    if (c.goal == LouGoal.signup) return signup(e, u);
    return const LouReply(text: 'Très bien ! De quoi avez-vous besoin ?',
        suggestions: ['Trouver un professionnel', 'Où sont mes messages ?']);
  }
}

extension on LouAnalysis {
  LouAnalysis copyPage(String page) => LouAnalysis(
      text: text, normalized: normalized, tokens: tokens, intent: LouIntent.navigate, page: page);
}
