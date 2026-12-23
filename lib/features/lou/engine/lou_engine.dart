import 'package:flutter/foundation.dart';

import '../models/lou_action.dart';
import '../models/lou_context.dart';
import '../models/lou_reply.dart';
import 'context_manager.dart';
import 'flows.dart';
import 'intent_engine.dart';
import 'lou_text.dart';
import 'platform_search.dart';
import 'response_builder.dart';
import 'service_matcher.dart';

/// Moteur interne de Lou (niveau 1) : comprend, garde le contexte de la
/// session, interroge OnGère et propose des actions. Aucune IA externe,
/// aucun coût, aucun message envoyé à un serveur.
class LouEngine {
  LouEngine({PlatformSearch? search, this.intents = const IntentEngine(), this.rb = const ResponseBuilder()})
      : search = search ?? PlatformSearch();

  final PlatformSearch search;
  final IntentEngine intents;
  final ResponseBuilder rb;
  final ctx = LouConversationContext();
  List<LouCategory> categories = const [];

  ServiceMatcher get matcher => intents.matcher;

  Future<void> loadCategories() async {
    final cats = await search.categories();
    if (cats.isNotEmpty) categories = cats;
  }

  void reset() => ctx.clear();

  LouReply welcome(LouUserContext u) {
    if (u.connected && !u.profilComplet) {
      ctx.goal = LouGoal.profile;
      ctx.pending = LouPending.none;
    }
    return rb.welcome(u);
  }

  Future<LouReply> reply(String text, LouUserContext u) async {
    if (categories.isEmpty) await loadCategories();
    final a = intents.analyze(text, categories);
    final n = a.normalized;
    bool has(List<String> k) => LouText.any(n, a.tokens, k);
    _absorb(a, u);

    // Raccourcis de conversation (souvent issus des suggestions).
    if (has(['autre quartier', 'autre commune', 'autre ville', 'ailleurs']) && ctx.service != null && a.place == null) {
      ctx.place = null;
      ctx.ask(LouPending.place);
      return rb.askPlace(ctx.service!, again: true);
    }
    if (has(['autre besoin', 'autre chose', 'autre metier', 'autre service'])) {
      ctx.service = null;
      ctx.lastResults = const [];
      ctx.goal = LouGoal.search;
      ctx.ask(LouPending.service);
      return rb.askService();
    }
    if (has(['reessayer la recherche'])) return runSearch(u);

    // Réponse à une question en attente.
    final pendingReply = await _answerPending(a, u);
    if (pendingReply != null) return pendingReply;

    switch (a.intent) {
      case LouIntent.restart:
        ctx.clear();
        return rb.welcome(u);
      case LouIntent.findService:
        return _findService(a, u);
      case LouIntent.provideInfo:
        if (ctx.goal == LouGoal.search && ctx.service != null) return runSearch(u);
        if (ctx.goal == LouGoal.signup) return Flows.signup(this, u);
        if (ctx.goal == LouGoal.profile) return Flows.profile(this, u);
        if (a.urgent) {
          ctx.goal = LouGoal.search;
          ctx.ask(LouPending.service);
          return const LouReply(text: "Je m'en occupe. De quel professionnel avez-vous besoin ?",
              suggestions: ['Un plombier', 'Un électricien', 'Un serrurier']);
        }
        return rb.notUnderstood(ctx);
      case LouIntent.seeResults:
        if (ctx.service == null) return _findService(a, u);
        if (ctx.lastResults.isEmpty) return runSearch(u);
        return LouReply(
          text: 'Voici la liste complète.',
          action: LouAction(type: 'search_service',
              params: {'categorie_id': ctx.service!.category.id, 'categorie_nom': ctx.service!.category.nom},
              label: 'Ouvrir la liste'),
        );
      case LouIntent.prepareRequest:
        return Flows.prepareRequest(this, u);
      case LouIntent.signup:
        return Flows.startSignup(this, u, a);
      case LouIntent.explainFields:
        return rb.explainFields(u.connected ? u.isTechnicien : ctx.role == 'technicien');
      case LouIntent.updateProfile:
        return Flows.updateProfile(this, u, a);
      case LouIntent.navigate:
      case LouIntent.login:
      case LouIntent.password:
        return Flows.navigate(this, u, a);
      case LouIntent.yes:
        return Flows.yes(this, u);
      case LouIntent.no:
        ctx.pending = LouPending.none;
        return const LouReply(text: "D'accord. Autre chose pour vous ?", suggestions: ['Trouver un professionnel']);
      case LouIntent.about:
        return rb.about();
      case LouIntent.pricing:
        return rb.pricing();
      case LouIntent.help:
        return rb.help(u);
      case LouIntent.thanks:
        return const LouReply(text: 'Avec plaisir ! Autre chose ?', suggestions: ['Trouver un professionnel']);
      case LouIntent.bye:
        return const LouReply(text: 'À bientôt sur OnGère !');
      case LouIntent.greeting:
        return rb.welcome(u);
      case LouIntent.unknown:
        return rb.notUnderstood(ctx);
    }
  }

  /// Mémorise tout ce que le message apporte, pour ne jamais le redemander.
  void _absorb(LouAnalysis a, LouUserContext u) {
    if (a.place != null) ctx.place = a.place;
    if (a.urgent) ctx.urgent = true;
    if (a.email != null) ctx.email = a.email;
    if (a.nomComplet != null) {
      ctx.nomComplet = a.nomComplet;
      ctx.prenom = a.prenom;
    }
    if (a.role != null) ctx.role = a.role;
    if (a.pays != null) ctx.pays = a.pays;
    if (a.service.found) {
      ctx.setService(a.service.best!, besoinText: _besoin(a));
      final proSignup = ctx.goal == LouGoal.signup && ctx.role == 'technicien';
      if (a.role == 'technicien' || proSignup) ctx.metier = a.service.best!.category.nom;
    }
  }

  /// Le besoin tel que l'utilisateur l'a formulé (pour préparer la demande).
  static String? _besoin(LouAnalysis a) {
    if (a.tokens.length < 3) return null;
    final t = a.text.length > 300 ? a.text.substring(0, 300) : a.text;
    return t;
  }

  Future<LouReply?> _answerPending(LouAnalysis a, LouUserContext u) async {
    switch (ctx.pending) {
      case LouPending.clarifyService:
        final pick = a.service.found ? a.service.best : matcher.pickOption(a.normalized, a.tokens, ctx.serviceOptions);
        if (pick == null) return null;
        ctx.setService(pick, besoinText: ctx.besoin);
        ctx.pending = LouPending.none;
        return runSearch(u);
      case LouPending.service:
        if (!a.service.found && !a.service.isAmbiguous) return null;
        ctx.pending = LouPending.none;
        return _findService(a, u);
      case LouPending.place:
        if (ctx.place == null && a.intent == LouIntent.unknown) {
          ctx.place = intents.freePlace(a, ctx.pays ?? u.pays);
        }
        if (ctx.place == null) return null;
        ctx.pending = LouPending.none;
        return ctx.goal == LouGoal.profile ? Flows.profile(this, u) : await runSearch(u);
      case LouPending.pays:
        if (ctx.pays == null) return null;
        ctx.pending = LouPending.none;
        return ctx.goal == LouGoal.signup ? Flows.signup(this, u) : await runSearch(u);
      case LouPending.role:
        if (ctx.role == null) return null;
        ctx.pending = LouPending.none;
        return Flows.signup(this, u);
      case LouPending.profileField:
        return Flows.profileAnswer(this, u, a);
      case LouPending.none:
        return null;
    }
  }

  LouReply _findService(LouAnalysis a, LouUserContext u) {
    ctx.goal = LouGoal.search;
    if (a.service.isAmbiguous) {
      ctx.serviceOptions = a.service.options;
      ctx.besoin ??= _besoin(a);
      ctx.ask(LouPending.clarifyService);
      return rb.clarify(a.service.options, a.service.question);
    }
    if (ctx.service == null) {
      ctx.ask(LouPending.service);
      return rb.askService();
    }
    return _deferred;
  }

  // Marqueur interne : la recherche asynchrone est lancée par runSearch.
  static const _deferred = LouReply(text: '');

  /// Recherche les professionnels réels, en demandant d'abord ce qui manque.
  Future<LouReply> runSearch(LouUserContext u) async {
    final s = ctx.service;
    if (s == null) {
      ctx.ask(LouPending.service);
      return rb.askService();
    }
    ctx.goal = LouGoal.search;
    final pays = u.connected ? u.pays : (ctx.pays ?? ctx.place?.pays);
    var place = ctx.place ?? (u.connected ? u.homePlace : null);
    if (place == null && !ctx.askedTwice(LouPending.place)) {
      final again = (ctx.asked[LouPending.place] ?? 0) > 0;
      ctx.ask(LouPending.place);
      return rb.askPlace(s, again: again);
    }
    if (pays == null) {
      ctx.ask(LouPending.pays);
      return rb.askPays();
    }
    try {
      final r = await search.search(s, pays, place);
      ctx.lastResults = r.pros;
      ctx.lastTotal = r.countryTotal;
      ctx.pending = LouPending.none;
      return rb.results(s, place, r, pays, u, ctx.urgent);
    } catch (e) {
      debugPrint('[Lou] recherche impossible : $e');
      return rb.searchFailed();
    }
  }

  /// Point d'entrée unique : résout aussi le marqueur de recherche différée.
  Future<LouReply> process(String text, LouUserContext u) async {
    final r = await reply(text, u);
    if (identical(r, _deferred)) return runSearch(u);
    return r;
  }
}
