import 'package:flutter_test/flutter_test.dart';
import 'package:formelpro/features/lou/models/lou_context.dart';
import 'package:formelpro/features/lou/services/lou_local_engine.dart';
import 'package:formelpro/features/lou/services/lou_text.dart';

// Extrait réel de categories_services (OnGère).
const cats = [
  LouCategory(id: 'c-plomb', nom: 'Plomberie', slug: 'plomberie'),
  LouCategory(id: 'c-elec', nom: 'Électricité', slug: 'electricite'),
  LouCategory(id: 'c-clim', nom: 'Froid & Clim', slug: 'climatisation'),
  LouCategory(id: 'c-peint', nom: 'Peinture', slug: 'peinture'),
  LouCategory(id: 'c-meca', nom: 'Mécanique', slug: 'mecanique'),
  LouCategory(id: 'c-liv', nom: 'Courses / Livraison', slug: 'livraison'),
  LouCategory(id: 'c-gaz', nom: 'Livraison de Gaz', slug: 'gaz'),
  LouCategory(id: 'c-men', nom: 'Servante de maison', slug: 'menage'),
  LouCategory(id: 'c-serr', nom: 'Serrurerie', slug: 'serrurerie'),
];

const visitor = LouUserContext.visitor;
const client = LouUserContext(connected: true, uid: 'u1', role: 'client', profilComplet: true);
const tech = LouUserContext(connected: true, uid: 'u2', role: 'technicien', profilComplet: true);

void main() {
  const engine = LouLocalEngine();

  String? catOf(String text, [LouUserContext u = client]) {
    final r = engine.answer(text, u, cats);
    return r?.action?.type == 'search_service' ? r!.action!.param('categorie_id') : null;
  }

  group('Compréhension des besoins', () {
    final cases = {
      'Mon robinet fuit': 'c-plomb',
      "Je n'ai plus de courant": 'c-elec',
      'Je veux une bouteille de gaz': 'c-gaz',
      'Ma voiture est en panne': 'c-meca',
      'Je dois envoyer un colis': 'c-liv',
      'Je cherche quelqu\'un pour peindre ma maison': 'c-peint',
      'ma clim ne refroidit plus': 'c-clim',
      'je suis enfermé dehors, la serrure est cassée': 'c-serr',
      'il me faut une ménagère': 'c-men',
    };
    cases.forEach((text, expected) {
      test('« $text » → $expected', () => expect(catOf(text), expected));
    });

    test('tolère les fautes de frappe', () {
      expect(catOf('je cherche un plonbier'), 'c-plomb');
      expect(catOf('besoin d un electrisien'), 'c-elec');
      expect(catOf('MA VOITTURE démarre pas'), 'c-meca');
      expect(catOf('livraizon de gaz svp'), 'c-gaz');
    });

    test('« livraison de gaz » vise le gaz, pas les courses', () {
      expect(catOf('Vous faites la livraison de gaz ?'), 'c-gaz');
    });

    test('pas de faux positif sur des mots proches', () {
      expect(catOf('par la suite je verrai'), isNull);
    });

    test('n\'invente pas un métier absent de la base', () {
      final r = engine.answer('je cherche un traiteur pour un buffet', client, cats);
      expect(r?.action, isNull);
    });

    test('propose de préparer la demande à un client connecté', () {
      final r = engine.answer('mon robinet fuit', client, cats)!;
      expect(r.suggestions, contains('Préparer ma demande'));
      expect(r.degraded, isTrue);
    });
  });

  group('Navigation', () {
    String? pageOf(String text, [LouUserContext u = client]) {
      final r = engine.answer(text, u, cats);
      return r?.action?.type == 'open_page' ? r!.action!.param('page') : null;
    }

    test('ouvre les pages existantes', () {
      expect(pageOf('Où sont mes messages ?'), 'messages');
      expect(pageOf('Je veux voir mes demandes'), 'demandes');
      expect(pageOf('Je veux voir mes demandes', tech), 'missions');
      expect(pageOf('Je veux modifier mon profil'), 'modifier_profil');
      expect(pageOf('mon profil'), 'profil');
      expect(pageOf('Comment consulter mes notifications ?'), 'notifications');
      expect(pageOf('Je veux changer mon mot de passe'), 'mot_de_passe');
    });

    test('un visiteur est orienté vers la connexion', () {
      expect(pageOf('Où sont mes messages ?', visitor), 'connexion');
      final r = engine.answer('mes notifications', visitor, cats)!;
      expect(r.text, contains('connecté'));
    });

    test('mot de passe oublié accessible sans compte', () {
      expect(pageOf('mot de passe oublié', visitor), 'mot_de_passe');
    });
  });

  group('Inscription', () {
    test('un visiteur qui veut s\'inscrire', () {
      final r = engine.answer('je veux créer un compte', visitor, cats)!;
      expect(r.action?.type, 'start_signup');
      expect(r.text, contains('?'));
    });

    test('un professionnel qui veut proposer ses services', () {
      final r = engine.answer('Je veux proposer mes services', visitor, cats)!;
      expect(r.action?.type, 'start_signup');
      expect(r.action?.param('role'), 'technicien');
      expect(r.text, contains('Quel est votre métier'));
    });

    test('aucune donnée personnelle dans les actions locales', () {
      final r = engine.answer('je m\'appelle Awa Koné, awa@mail.com, je veux créer un compte', visitor, cats)!;
      expect(r.action!.params.keys, isNot(contains('email')));
      expect(r.action!.params.values.join(' '), isNot(contains('Awa')));
    });
  });

  test('demande incomprise → null (le contrôleur propose de reformuler)', () {
    expect(engine.answer('xyzzy blorp', client, cats), isNull);
    expect(engine.answer('   ', client, cats), isNull);
  });

  group('LouText', () {
    test('normalise accents et ponctuation', () {
      expect(LouText.normalize('  Électricité, ÇA marche ?! '), 'electricite ca marche');
    });
    test('distance d\'édition', () {
      expect(LouText.distance('plombier', 'plonbier'), 1);
      expect(LouText.distance('', 'abc'), 3);
    });
  });
}
