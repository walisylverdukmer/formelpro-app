import 'package:flutter_test/flutter_test.dart';
import 'package:formelpro/features/lou/engine/external_ai_provider.dart';
import 'package:formelpro/features/lou/engine/lou_engine.dart';
import 'package:formelpro/features/lou/engine/platform_search.dart';
import 'package:formelpro/features/lou/models/lou_action.dart';
import 'package:formelpro/features/lou/models/lou_context.dart';
import 'package:formelpro/features/lou/models/lou_message.dart';
import 'package:formelpro/features/lou/models/lou_reply.dart';
import 'package:formelpro/features/lou/services/lou_action_executor.dart';
import 'package:formelpro/features/lou/services/lou_bridge.dart';
import 'package:formelpro/features/lou/services/lou_controller.dart';

import 'lou_test_support.dart';

void main() {
  late FakeBackend backend;
  late FakeProSource source;
  late DateTime now;
  late LouController c;

  LouController make(LouUserContext user, {bool externalAi = false}) {
    final engine = LouEngine(search: PlatformSearch(source: source))..categories = cats;
    return LouController(backend: backend, engine: engine, clock: () => now, listenAuth: false, externalAi: externalAi)
      ..user = user;
  }

  setUp(() {
    backend = FakeBackend();
    source = demoSource();
    now = DateTime(2026, 12, 23, 10);
    LouBridge.clearSessionData();
  });

  group('Moteur interne (aucune IA externe)', () {
    test('IA externe désactivée par défaut', () {
      expect(LouConfig.externalAiEnabled, isFalse);
    });

    test('visiteur : accueil puis vraie recherche, sans appel au serveur IA', () async {
      c = make(visitor);
      c.open();
      expect(c.messages.single.text, contains('Lou'));
      await c.send('  mon   robinet fuit ');
      expect(c.messages[1].text, 'mon robinet fuit'); // nettoyé
      await c.send('Abobo');
      expect(c.messages.last.pros.single.nom, 'Koffi Yao');
      expect(backend.sentHistories, isEmpty);
      expect(c.loading, isFalse);
    });

    test('message incompris : reste en interne si l\'IA est désactivée', () async {
      c = make(client);
      await c.send('xyzzy blorp');
      expect(backend.sentHistories, isEmpty);
      expect(c.messages.last.fromExternalAi, isFalse);
    });

    test('IA activée : consultée seulement si le moteur n\'a pas compris', () async {
      c = make(client, externalAi: true);
      await c.send('mon robinet fuit à Abobo');
      expect(backend.sentHistories, isEmpty);
      backend.script.add(const LouReply(text: 'Réponse externe', fromExternalAi: true));
      await c.send('xyzzy blorp');
      expect(backend.sentHistories.length, 1);
      expect(c.messages.last.fromExternalAi, isTrue);
    });

    test('IA externe indisponible : Lou n\'est jamais bloquée', () async {
      c = make(client, externalAi: true);
      backend.script.add(const LouException(LouErrorKind.aiUnavailable, 'indisponible'));
      await c.send('xyzzy blorp');
      final m = c.messages.last;
      expect(m.isError, isFalse);
      expect(m.fromExternalAi, isFalse);
      expect(m.text, isNotEmpty);
    });

    test('accueil personnalisé et profil incomplet', () {
      c = make(const LouUserContext(connected: true, uid: 'u', prenom: 'Awa', profilComplet: true));
      c.open();
      expect(c.messages.single.text, contains('Awa'));
      c = make(const LouUserContext(connected: true, uid: 'u', profilComplet: false));
      c.open();
      expect(c.messages.single.text, contains('terminer votre inscription'));
    });

    test('ignore les messages vides', () async {
      c = make(client);
      await c.send('   ');
      expect(c.messages, isEmpty);
    });

    test('anti-abus : trop de messages en une minute', () async {
      c = make(client);
      for (var i = 0; i <= LouController.burstLimit; i++) {
        await c.send('bonjour $i');
      }
      expect(c.messages.last.text, contains('un peu vite'));
      now = now.add(const Duration(minutes: 2));
      await c.send('bonjour');
      expect(c.messages.last.text, isNot(contains('un peu vite')));
    });
  });

  group('Mémoire de session uniquement', () {
    test('expire après 30 min d\'inactivité (messages et contexte)', () async {
      c = make(client);
      await c.send('je cherche un plombier');
      expect(c.engine.ctx.service, isNotNull);
      now = now.add(const Duration(minutes: 31));
      c.open();
      expect(c.messages.length, 1);
      expect(c.engine.ctx.service, isNull);
    });

    test('reste active avant l\'expiration', () async {
      c = make(client);
      await c.send('bonjour');
      now = now.add(const Duration(minutes: 20));
      c.open();
      expect(c.messages.length, 2);
    });

    test('nouvelle conversation : efface messages, contexte et brouillons', () async {
      c = make(client);
      await c.send('je cherche un plombier à Abobo');
      LouBridge.requestDraft = 'brouillon';
      LouBridge.profilePrefill.value = {'prenom': 'Awa'};
      c.reset();
      expect(c.messages, isEmpty);
      expect(c.engine.ctx.lastResults, isEmpty);
      expect(LouBridge.requestDraft, isNull);
      expect(LouBridge.profilePrefill.value, isNull);
    });

    test('aucun historique permanent : une nouvelle instance démarre vide', () async {
      c = make(client);
      await c.send('bonjour');
      expect(make(client).messages, isEmpty);
    });

    test('limite la taille de la session', () async {
      c = make(client);
      for (var i = 0; i < 30; i++) {
        now = now.add(const Duration(seconds: 5));
        await c.send('message $i');
      }
      expect(c.messages.length, LouController.maxMessages);
    });
  });

  group('Actions guidées et confirmations', () {
    LouMessage msgWith(LouAction a) => LouMessage(id: 'x', author: LouAuthor.lou, text: 't', action: a);

    const update = LouAction(type: 'update_profile', params: {'commune': 'Cocody'}, label: 'Mettre à jour');

    test('le serveur valide d\'abord, puis confirmation, puis exécution', () async {
      c = make(client);
      final before = LouBridge.profileChanged.value;
      final m = msgWith(update);
      LouAction? shown;
      final r = await c.runAction(m, (a) async {
        shown = a;
        return true;
      });
      expect(backend.prepared.single.params, {'commune': 'Cocody'});
      expect(shown?.token, 'sig'); // la confirmation porte sur l'action validée
      expect(r?.status, LouExecStatus.done);
      expect(backend.executed.single.token, 'sig');
      expect(LouBridge.profileChanged.value, before + 1);
      expect(m.actionState, LouActionState.done);
    });

    test('refus de confirmation → rien n\'est exécuté', () async {
      c = make(client);
      final m = msgWith(update);
      await c.runAction(m, (_) async => false);
      expect(backend.executed, isEmpty);
      expect(m.actionState, LouActionState.cancelled);
    });

    test('refus du serveur à la préparation → rien demandé, rien exécuté', () async {
      c = make(client);
      backend.prepareResult = const LouException(LouErrorKind.forbidden, "Cette action n'est pas autorisée.");
      var asked = false;
      final m = msgWith(update);
      await c.runAction(m, (_) async => asked = true);
      expect(asked, isFalse);
      expect(backend.executed, isEmpty);
      expect(c.messages.last.text, "Cette action n'est pas autorisée.");
    });

    test('session expirée à l\'exécution → message simple', () async {
      c = make(client);
      backend.executeResult = const LouException(LouErrorKind.sessionExpired, 'Votre session a expiré.');
      final m = msgWith(update);
      await c.runAction(m, (_) async => true);
      expect(m.actionState, LouActionState.failed);
      expect(c.messages.last.text, 'Votre session a expiré.');
    });

    test('visiteur : action réservée → connexion proposée, rien exécuté', () async {
      c = make(visitor);
      const prep = LouAction(type: 'prepare_request', params: {'categorie_id': 'c-plomb'}, label: 'l');
      var asked = false;
      final r = await c.runAction(msgWith(prep), (_) async => asked = true);
      expect(r?.status, LouExecStatus.needsAuth);
      expect(asked, isFalse);
      expect(backend.prepared, isEmpty);
      expect(c.messages.last.action?.param('page'), 'connexion');
    });

    test('une action déjà faite ne se relance pas', () async {
      c = make(client);
      final m = msgWith(update)..actionState = LouActionState.done;
      expect(await c.runAction(m, (_) async => true), isNull);
      expect(backend.executed, isEmpty);
    });
  });
}
