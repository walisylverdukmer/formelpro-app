import 'package:flutter_test/flutter_test.dart';
import 'package:formelpro/features/lou/models/lou_action.dart';
import 'package:formelpro/features/lou/models/lou_reply.dart';
import 'package:formelpro/features/lou/services/lou_api.dart';

void main() {
  group('LouAction.fromJson (réponse serveur)', () {
    test('refuse un type d\'action inconnu (ex. suppression, paiement)', () {
      expect(LouAction.fromJson({'type': 'delete_account', 'params': {}}), isNull);
      expect(LouAction.fromJson({'type': 'pay', 'params': {}}), isNull);
      expect(LouAction.fromJson('open_page'), isNull);
    });

    test('lit une action valide', () {
      final a = LouAction.fromJson({
        'type': 'open_page',
        'params': {'page': 'messages'},
        'label': 'Ouvrir mes messages',
        'requires_auth': true,
      })!;
      expect(a.param('page'), 'messages');
      expect(a.requiresAuth, isTrue);
      expect(a.mustConfirm, isFalse);
    });

    test('préparation de demande et modification : toujours confirmées', () {
      for (final t in ['prepare_request', 'update_profile']) {
        final a = LouAction.fromJson({'type': t, 'params': {}, 'requires_confirmation': false})!;
        expect(a.mustConfirm, isTrue, reason: t);
      }
    });

    test('seule la modification de profil passe par le serveur', () {
      expect(const LouAction(type: 'update_profile', params: {}, label: '').isServerSide, isTrue);
      expect(const LouAction(type: 'open_page', params: {}, label: '').isServerSide, isFalse);
    });
  });

  group('Message de demande préparé', () {
    test('n\'utilise que les informations données', () {
      const a = LouAction(
        type: 'prepare_request',
        params: {'categorie_nom': 'Plomberie', 'commune': 'Cocody', 'description': 'Mon robinet fuit', 'urgent': true},
        label: '',
      );
      expect(a.requestDraft,
          "Bonjour, je vous contacte via OnGère pour : Plomberie, à Cocody. Mon robinet fuit. C'est urgent. Êtes-vous disponible ?");
      expect(a.confirmationText, contains('rien ne sera envoyé sans votre accord'));
    });

    test('sans détail : message minimal, sans invention', () {
      const a = LouAction(type: 'prepare_request', params: {'categorie_nom': 'Peinture'}, label: '');
      expect(a.requestDraft, 'Bonjour, je vous contacte via OnGère pour : Peinture. Êtes-vous disponible ?');
    });

    test('confirmation de modification : liste les champs', () {
      const a = LouAction(type: 'update_profile', params: {'commune': 'Yopougon', 'disponible': false}, label: '');
      expect(a.confirmationText, contains('Commune : Yopougon'));
      expect(a.confirmationText, contains('Disponibilité : indisponible'));
    });
  });

  group('LouReply.fromJson', () {
    test('valeurs par défaut sûres', () {
      final r = LouReply.fromJson({'reply': '', 'suggestions': ['a', 3, '', 'b', 'c', 'd', 'e']});
      expect(r.text, 'Pouvez-vous reformuler votre demande ?');
      expect(r.suggestions, ['a', 'b', 'c', 'd']);
      expect(r.action, isNull);
    });
  });

  group('Erreurs serveur → messages simples', () {
    LouErrorKind kind(int s, [Object? d]) => SupabaseLouBackend.mapFunctionError(s, d).kind;

    test('codes HTTP', () {
      expect(kind(401), LouErrorKind.sessionExpired);
      expect(kind(401, {'error': 'auth_required', 'message': 'Connectez-vous.'}), LouErrorKind.forbidden);
      expect(kind(403), LouErrorKind.forbidden);
      expect(kind(404), LouErrorKind.aiUnavailable); // fonction non déployée
      expect(kind(410), LouErrorKind.expired);
      expect(kind(429), LouErrorKind.rateLimited);
      expect(kind(503), LouErrorKind.aiUnavailable);
      expect(kind(500), LouErrorKind.server);
    });

    test('reprend le message du serveur quand il existe', () {
      final e = SupabaseLouBackend.mapFunctionError(429, {'error': 'rate_limited', 'message': 'Patientez une minute.'});
      expect(e.message, 'Patientez une minute.');
    });
  });
}
