import 'package:flutter_test/flutter_test.dart';
import 'package:formelpro/features/lou/engine/context_manager.dart';
import 'package:formelpro/features/lou/engine/intent_engine.dart';
import 'package:formelpro/features/lou/engine/lou_engine.dart';
import 'package:formelpro/features/lou/engine/lou_text.dart';
import 'package:formelpro/features/lou/engine/platform_search.dart';
import 'package:formelpro/features/lou/models/lou_context.dart';
import 'package:formelpro/features/lou/models/lou_reply.dart';

import 'lou_test_support.dart';

void main() {
  late FakeProSource source;
  late LouEngine engine;

  setUp(() {
    source = demoSource();
    engine = LouEngine(search: PlatformSearch(source: source))..categories = cats;
  });

  Future<LouReply> say(String text, [LouUserContext u = client]) => engine.process(text, u);

  // ─── Compréhension ──────────────────────────────────────────────────────────

  group('Métiers et besoins du quotidien', () {
    const intents = IntentEngine();
    String? slugOf(String text) => intents.analyze(text, cats).service.best?.category.slug;

    final cases = {
      'Mon robinet fuit': 'plomberie',
      "Je n'ai plus de courant": 'electricite',
      'Je veux une bouteille de gaz': 'gaz',
      'Ma voiture ne démarre plus': 'mecanique',
      'Je dois envoyer un colis': 'livraison',
      'Je veux nettoyer ma maison': 'nettoyage_pro',
      'Je cherche quelqu\'un pour peindre ma maison': 'peinture',
      'ma clim ne refroidit plus': 'climatisation',
      'je suis enfermé dehors, la serrure est cassée': 'serrurerie',
      'il me faut une ménagère': 'menage',
      'je cherche un traiteur pour un buffet': 'traiteur',
      'mon portail en fer est cassé, il faut souder': 'soudure',
      'je veux construire un mur': 'maconnerie',
    };
    cases.forEach((text, expected) {
      test('« $text » → $expected', () => expect(slugOf(text), expected));
    });

    test('fautes de frappe', () {
      expect(slugOf('je cherche un plonbier'), 'plomberie');
      expect(slugOf('besoin d un electrisien'), 'electricite');
      expect(slugOf('MA VOITTURE démarre pas'), 'mecanique');
      expect(slugOf('livraizon de gaz svp'), 'gaz');
    });

    test('synonymes', () {
      expect(slugOf('il me faut un dépanneur pour la tuyauterie'), 'plomberie');
      expect(slugOf('coupure de lumière chez moi'), 'electricite');
      expect(slugOf('mon frigo ne fait plus de froid'), 'climatisation');
    });

    test('« livraison de gaz » vise le gaz, pas les courses', () {
      expect(slugOf('Vous faites la livraison de gaz ?'), 'gaz');
    });

    test('pas de faux positif', () {
      expect(slugOf('par la suite je verrai'), isNull);
      expect(slugOf('bonjour'), isNull);
    });

    test('n\'invente pas une catégorie absente de la base', () {
      final few = cats.where((c) => c.slug != 'traiteur').toList();
      expect(intents.analyze('je cherche un traiteur', few).service.found, isFalse);
    });
  });

  // ─── Ambiguïté, contexte, plusieurs tours ───────────────────────────────────

  group('Conversation sur plusieurs tours', () {
    test('plombier → commune ? → Abobo : la recherche continue à Abobo', () async {
      final r1 = await say('Je cherche un plombier', visitor);
      expect(engine.ctx.pending, LouPending.place);
      expect(r1.text, contains('?'));

      final r2 = await say('Abobo', visitor);
      expect(r2.pros.map((p) => p.id), ['p1']); // le vrai plombier d'Abobo
      expect(r2.action?.type, 'search_service');
      expect(r2.action?.param('categorie_id'), 'c-plomb');
      expect(source.calls, ['plomberie|CIV']);
    });

    test('ne redemande pas le lieu déjà donné dans la phrase', () async {
      final r = await say('mon robinet fuit à Cocody', visitor);
      expect(r.pros.single.id, 'p2');
      expect(engine.ctx.asked[LouPending.place], isNull);
    });

    test('utilisateur connecté : utilise sa commune de profil', () async {
      final r = await say('mon robinet fuit', clientAbobo);
      expect(r.pros.single.id, 'p1');
    });

    test('demande ambiguë → une seule question de précision', () async {
      final r = await say("j'ai une panne", visitor);
      expect(engine.ctx.pending, LouPending.clarifyService);
      expect(r.suggestions, isNotEmpty);
      await say('électricité', visitor);
      expect(engine.ctx.service?.category.slug, 'electricite');
    });

    test('garde le besoin et le lieu quand on change de métier', () async {
      await say('je cherche un plombier à Abobo', visitor);
      await say('autre besoin', visitor);
      final r = await say('un électricien', visitor);
      expect(engine.ctx.place?.label, 'Abobo');
      // Personne à Abobo : repli honnête sur le pays, sans inventer.
      expect(r.pros.single.id, 'e1');
      expect(r.text, isNot(contains('Abobo :')));
    });

    test('aucun résultat → le dit, n\'invente personne', () async {
      final r = await say('une bouteille de gaz à Cocody', visitor);
      expect(r.pros, isEmpty);
      expect(r.text, contains('Aucun'));
    });

    test('pays : un visiteur à Douala voit le Cameroun', () async {
      final r = await say('plombier à Douala', visitor);
      expect(r.pros.single.id, 'p3');
      expect(source.calls.last, 'plomberie|CMR');
    });

    test('« peu importe » : recherche dans tout le pays', () async {
      await say('je cherche un plombier', client);
      final r = await say('peu importe', client);
      expect(r.pros.length, 2);
    });

    test('recherche impossible → message clair et « réessayer »', () async {
      source.error = Exception('réseau');
      final r = await say('plombier à Abobo', visitor);
      expect(r.suggestions, contains('Réessayer la recherche'));
      source.error = null;
      final r2 = await say('Réessayer la recherche', visitor);
      expect(r2.pros.single.id, 'p1');
    });

    test('cache : une seule requête pour deux recherches identiques', () async {
      await say('plombier à Abobo', visitor);
      await say('autre quartier', visitor);
      await say('Cocody', visitor);
      expect(source.calls.length, 1);
    });

    test('nouvelle conversation : le contexte est effacé', () async {
      await say('plombier à Abobo', visitor);
      engine.reset();
      expect(engine.ctx.service, isNull);
      expect(engine.ctx.place, isNull);
    });

    test('message incompris → understood=false (IA externe possible)', () async {
      final r = await say('xyzzy blorp', visitor);
      expect(r.understood, isFalse);
    });
  });

  // ─── Navigation, inscription, permissions ───────────────────────────────────

  group('Navigation', () {
    Future<String?> pageOf(String text, [LouUserContext u = client]) async {
      engine.reset();
      final r = await say(text, u);
      return r.action?.type == 'open_page' ? r.action!.param('page') : null;
    }

    test('ouvre les pages existantes', () async {
      expect(await pageOf('Où sont mes messages ?'), 'messages');
      expect(await pageOf('Je veux voir mes demandes'), 'demandes');
      expect(await pageOf('Je veux voir mes demandes', tech), 'missions');
      expect(await pageOf('Je veux modifier mon profil'), 'modifier_profil');
      expect(await pageOf('Comment consulter mes notifications ?'), 'notifications');
      expect(await pageOf('Je veux changer mon mot de passe'), 'mot_de_passe');
    });

    test('visiteur : pages de compte protégées', () async {
      final r = await say('Où sont mes messages ?', visitor);
      expect(r.action?.param('page'), 'connexion');
      expect(r.suggestions, contains('Me connecter'));
    });

    test('mot de passe oublié accessible sans compte', () async {
      expect(await pageOf('mot de passe oublié', visitor), 'mot_de_passe');
    });

    test('client : les documents de vérification ne le concernent pas', () async {
      expect(await pageOf('vérifier mes documents', client), isNull);
      expect(await pageOf('vérifier mes documents', tech), 'verification_documents');
    });
  });

  group('Inscription guidée (visiteur)', () {
    test('rôle → pays → création de compte, une question à la fois', () async {
      final r1 = await say('je veux créer un compte', visitor);
      expect(engine.ctx.pending, LouPending.role);
      expect(r1.action, isNull);
      final r2 = await say('je cherche un service', visitor);
      expect(r2.text, contains('Cameroun'));
      final r3 = await say("Côte d'Ivoire", visitor);
      expect(r3.action?.type, 'start_signup');
      expect(r3.action?.params, {'role': 'client', 'pays': 'CIV'});
    });

    test('professionnel : métier retenu, rien redemandé', () async {
      await say('je suis plombier et je veux proposer mes services', visitor);
      final r = await say('Cameroun', visitor);
      expect(r.action?.params['role'], 'technicien');
      expect(r.action?.params['pays'], 'CMR');
      expect(r.text, contains('Plomberie'));
    });

    test('n\'utilise que l\'e-mail donné par l\'utilisateur, jamais de mot de passe', () async {
      await say('je veux créer un compte, mon email est awa@mail.com', visitor);
      await say('je cherche un service', visitor);
      final r = await say('Cameroun', visitor);
      expect(r.action?.params['email'], 'awa@mail.com');
      expect(r.action?.params.keys, isNot(contains('password')));
    });

    test('un utilisateur connecté n\'est pas réinscrit', () async {
      final r = await say('je veux créer un compte', client);
      expect(r.action, isNull);
    });
  });

  group('Actions et permissions', () {
    test('préparer une demande : réservé aux comptes', () async {
      await say('mon robinet fuit à Abobo', visitor);
      final r = await say('préparer ma demande', visitor);
      expect(r.action?.param('page'), 'connexion');
      expect(r.suggestions, contains('Créer un compte'));
    });

    test('client connecté : demande préparée avec son besoin, confirmation exigée', () async {
      await say('mon robinet fuit à Abobo, c\'est urgent', client);
      final r = await say('préparer ma demande', client);
      final a = r.action!;
      expect(a.type, 'prepare_request');
      expect(a.mustConfirm, isTrue);
      expect(a.params['categorie_id'], 'c-plomb');
      expect(a.params['commune'], 'Abobo');
      expect(a.params['urgent'], true);
    });

    test('modifier sa commune : action serveur confirmée, sans signature locale', () async {
      final r = await say("j'habite maintenant à Cocody", client);
      final a = r.action!;
      expect(a.type, 'update_profile');
      expect(a.params['commune'], 'Cocody');
      expect(a.token, isNull); // le serveur la signe à l'étape « prepare »
      expect(a.mustConfirm, isTrue);
    });

    test('visiteur : aucune modification possible', () async {
      final r = await say("j'habite maintenant à Cocody", visitor);
      expect(r.action?.type, isNot('update_profile'));
    });

    test('profil incomplet : guide nom → lieu → préremplissage', () async {
      const incomplete = LouUserContext(connected: true, uid: 'u9', profilComplet: false);
      engine.welcome(incomplete);
      await say('oui', incomplete);
      await say("je m'appelle Awa Koné", incomplete);
      final r = await say('Yopougon', incomplete);
      expect(r.action?.type, 'prefill_profile');
      expect(r.action?.params['nom_complet'], 'Awa Koné');
      expect(r.action?.params['commune'], 'Yopougon');
    });
  });

  test('LouText : normalisation et distance', () {
    expect(LouText.normalize('  Électricité, ÇA marche ?! '), 'electricite ca marche');
    expect(LouText.distance('plombier', 'plonbier'), 1);
  });
}
