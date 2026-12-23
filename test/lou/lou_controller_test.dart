import 'package:flutter_test/flutter_test.dart';
import 'package:formelpro/features/lou/models/lou_action.dart';
import 'package:formelpro/features/lou/models/lou_context.dart';
import 'package:formelpro/features/lou/models/lou_message.dart';
import 'package:formelpro/features/lou/models/lou_reply.dart';
import 'package:formelpro/features/lou/services/lou_action_executor.dart';
import 'package:formelpro/features/lou/services/lou_api.dart';
import 'package:formelpro/features/lou/services/lou_bridge.dart';
import 'package:formelpro/features/lou/services/lou_controller.dart';

import 'lou_local_engine_test.dart' show cats, client, visitor;

/// Serveur simulé : renvoie la réponse ou l'erreur programmée.
class FakeBackend implements LouBackend {
  final List<Object> script = []; // LouReply ou LouException
  final List<List<Map<String, String>>> sentHistories = [];
  final List<LouAction> executed = [];
  Object? executeResult;

  @override
  Future<LouReply> chat(List<LouMessage> history, {required String page}) async {
    sentHistories.add(history.where((m) => !m.isError).map((m) => m.toApi()).toList());
    final next = script.isEmpty ? const LouReply(text: 'ok') : script.removeAt(0);
    if (next is LouException) throw next;
    return next as LouReply;
  }

  @override
  Future<String> execute(LouAction action) async {
    executed.add(action);
    final r = executeResult;
    if (r is LouException) throw r;
    return "C'est fait.";
  }
}

void main() {
  late FakeBackend backend;
  late DateTime now;
  late LouController c;

  LouController make(LouUserContext user) {
    final ctrl = LouController(backend: backend, clock: () => now, listenAuth: false)
      ..user = user
      ..categories = cats;
    return ctrl;
  }

  setUp(() {
    backend = FakeBackend();
    now = DateTime(2026, 12, 23, 10);
    LouBridge.clearSessionData();
  });

  group('Conversation', () {
    test('visiteur : accueil puis réponse du serveur', () async {
      c = make(visitor);
      c.open();
      expect(c.messages.single.text, contains('Lou'));
      expect(c.messages.single.suggestions, isNotEmpty);

      backend.script.add(const LouReply(text: 'Vous cherchez un plombier ?', suggestions: ['Oui']));
      await c.send('  mon   robinet fuit ');
      expect(c.messages[1].text, 'mon robinet fuit'); // nettoyé
      expect(c.messages.last.text, 'Vous cherchez un plombier ?');
      expect(c.loading, isFalse);
    });

    test('utilisateur connecté : accueil personnalisé', () {
      c = make(const LouUserContext(connected: true, uid: 'u', prenom: 'Awa', profilComplet: true));
      c.open();
      expect(c.messages.single.text, contains('Awa'));
    });

    test('profil incomplet : Lou propose de guider l\'inscription', () {
      c = make(const LouUserContext(connected: true, uid: 'u', profilComplet: false));
      c.open();
      expect(c.messages.single.text, contains('terminer votre inscription'));
    });

    test('ignore les messages vides', () async {
      c = make(client);
      await c.send('   ');
      expect(c.messages, isEmpty);
      expect(backend.sentHistories, isEmpty);
    });

    test('n\'envoie au serveur que la session en cours (sans erreurs)', () async {
      c = make(client);
      backend.script.add(const LouException(LouErrorKind.rateLimited, 'Patientez.'));
      await c.send('bonjour');
      await c.send('re-bonjour');
      final last = backend.sentHistories.last;
      expect(last.where((m) => m['text'] == 'Patientez.'), isEmpty);
      expect(last.last, {'role': 'user', 'text': 're-bonjour'});
    });
  });

  group('Gestion des erreurs', () {
    test('Gemini indisponible → mode simplifié', () async {
      c = make(client);
      backend.script.add(const LouException(LouErrorKind.aiUnavailable, 'Lou est momentanément indisponible.'));
      await c.send('mon robinet fuit');
      final m = c.messages.last;
      expect(m.degraded, isTrue);
      expect(m.action?.type, 'search_service');
    });

    test('hors connexion et demande incomprise → erreur + réessayer', () async {
      c = make(client);
      backend.script.add(const LouException(LouErrorKind.offline, 'Connexion impossible.'));
      await c.send('xyzzy');
      final err = c.messages.last;
      expect(err.isError, isTrue);
      expect(err.retryText, 'xyzzy');

      backend.script.add(const LouReply(text: 'Je vous écoute.'));
      await c.retry(err);
      expect(c.messages.where((m) => m.isError), isEmpty);
      expect(c.messages.last.text, 'Je vous écoute.');
    });

    test('session expirée → message clair et reconnexion proposée', () async {
      c = make(client);
      backend.script.add(const LouException(LouErrorKind.sessionExpired, 'Votre session a expiré.'));
      await c.send('mes messages');
      final m = c.messages.last;
      expect(m.isError, isTrue);
      expect(m.action?.param('page'), 'connexion');
    });

    test('erreur serveur → message simple, pas de détail technique', () async {
      c = make(client);
      backend.script.add(const LouException(LouErrorKind.server, 'Une erreur est survenue. Réessayez.'));
      await c.send('bonjour');
      expect(c.messages.last.text, 'Une erreur est survenue. Réessayez.');
    });
  });

  group('Mémoire de session uniquement', () {
    test('expire après 30 min d\'inactivité', () async {
      c = make(client);
      await c.send('bonjour');
      expect(c.messages, isNotEmpty);
      now = now.add(const Duration(minutes: 31));
      c.open();
      expect(c.messages.length, 1); // seulement le nouvel accueil
      expect(c.messages.single.isUser, isFalse);
    });

    test('reste active avant l\'expiration', () async {
      c = make(client);
      await c.send('bonjour');
      now = now.add(const Duration(minutes: 20));
      c.open();
      expect(c.messages.length, 2);
    });

    test('nouvelle conversation : efface messages et données temporaires', () async {
      c = make(client);
      await c.send('bonjour');
      LouBridge.requestDraft = 'brouillon';
      LouBridge.profilePrefill.value = {'prenom': 'Awa'};
      c.reset();
      expect(c.messages, isEmpty);
      expect(LouBridge.requestDraft, isNull);
      expect(LouBridge.profilePrefill.value, isNull);
    });

    test('aucun historique permanent : une nouvelle instance démarre vide', () async {
      c = make(client);
      await c.send('bonjour');
      final other = make(client);
      expect(other.messages, isEmpty);
    });

    test('limite la taille de la session', () async {
      c = make(client);
      for (var i = 0; i < 30; i++) {
        await c.send('message $i');
      }
      expect(c.messages.length, LouController.maxMessages);
    });
  });

  group('Actions guidées et confirmations', () {
    LouMessage msgWith(LouAction a) => LouMessage(id: 'x', author: LouAuthor.lou, text: 't', action: a);

    const update = LouAction(
      type: 'update_profile',
      params: {'commune': 'Cocody'},
      label: 'Mettre à jour',
      requiresAuth: true,
      requiresConfirmation: true,
      token: 'sig',
    );

    test('refus de confirmation → rien n\'est exécuté', () async {
      c = make(client);
      final m = msgWith(update);
      await c.runAction(m, (_) async => false);
      expect(backend.executed, isEmpty);
      expect(m.actionState, LouActionState.cancelled);
    });

    test('confirmation → exécution serveur et signal de mise à jour', () async {
      c = make(client);
      final before = LouBridge.profileChanged.value;
      final m = msgWith(update);
      var asked = false;
      final r = await c.runAction(m, (_) async => asked = true);
      expect(asked, isTrue);
      expect(r?.status, LouExecStatus.done);
      expect(backend.executed.single.params, {'commune': 'Cocody'});
      expect(LouBridge.profileChanged.value, before + 1);
      expect(m.actionState, LouActionState.done);
    });

    test('la confirmation est exigée même si le serveur l\'omet', () async {
      c = make(client);
      var asked = false;
      const noFlag = LouAction(type: 'update_profile', params: {'commune': 'X'}, label: 'l', token: 's');
      await c.runAction(msgWith(noFlag), (_) async {
        asked = true;
        return false;
      });
      expect(asked, isTrue);
    });

    test('modification refusée par le serveur → message simple', () async {
      c = make(client);
      backend.executeResult = const LouException(LouErrorKind.forbidden, "Cette action n'est pas autorisée.");
      final m = msgWith(update);
      await c.runAction(m, (_) async => true);
      expect(m.actionState, LouActionState.failed);
      expect(c.messages.last.text, "Cette action n'est pas autorisée.");
    });

    test('visiteur : action réservée → demande de connexion, rien exécuté', () async {
      c = make(visitor);
      const prep = LouAction(type: 'prepare_request', params: {'categorie_id': 'c-plomb'}, label: 'l');
      var asked = false;
      final r = await c.runAction(msgWith(prep), (_) async => asked = true);
      expect(r?.status, LouExecStatus.needsAuth);
      expect(asked, isFalse);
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
