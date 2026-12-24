import 'package:formelpro/features/lou/engine/platform_search.dart';
import 'package:formelpro/features/lou/engine/service_matcher.dart';
import 'package:formelpro/features/lou/models/lou_action.dart';
import 'package:formelpro/features/lou/models/lou_context.dart';
import 'package:formelpro/features/lou/models/lou_message.dart';
import 'package:formelpro/features/lou/models/lou_reply.dart';
import 'package:formelpro/features/lou/services/lou_api.dart';

/// Les 21 catégories réelles de categories_services (OnGère).
const cats = [
  LouCategory(id: 'c-taf', nom: 'Homme à tout faire', slug: 'homme-a-tout-faire'),
  LouCategory(id: 'c-plomb', nom: 'Plomberie', slug: 'plomberie'),
  LouCategory(id: 'c-elec', nom: 'Électricité', slug: 'electricite'),
  LouCategory(id: 'c-clim', nom: 'Froid & Clim', slug: 'climatisation'),
  LouCategory(id: 'c-macon', nom: 'Maçonnerie', slug: 'maconnerie'),
  LouCategory(id: 'c-menui', nom: 'Menuiserie', slug: 'menuiserie'),
  LouCategory(id: 'c-peint', nom: 'Peinture', slug: 'peinture'),
  LouCategory(id: 'c-serr', nom: 'Serrurerie', slug: 'serrurerie'),
  LouCategory(id: 'c-soud', nom: 'Soudure', slug: 'soudure'),
  LouCategory(id: 'c-men', nom: 'Servante de maison', slug: 'menage'),
  LouCategory(id: 'c-bar', nom: 'Serveuse de bar', slug: 'service_bar'),
  LouCategory(id: 'c-liv', nom: 'Courses / Livraison', slug: 'livraison'),
  LouCategory(id: 'c-gaz', nom: 'Livraison de Gaz', slug: 'gaz'),
  LouCategory(id: 'c-less', nom: 'Lessive', slug: 'lessive'),
  LouCategory(id: 'c-rep', nom: 'Repassage', slug: 'repassage'),
  LouCategory(id: 'c-net', nom: 'Nettoyage PRO', slug: 'nettoyage_pro'),
  LouCategory(id: 'c-meca', nom: 'Mécanique', slug: 'mecanique'),
  LouCategory(id: 'c-trait', nom: 'Traiteur', slug: 'traiteur'),
  LouCategory(id: 'c-cuis', nom: 'Cuisinier', slug: 'cuisinier'),
  LouCategory(id: 'c-anim', nom: 'Animateur', slug: 'animateur'),
  LouCategory(id: 'c-autre', nom: 'Autres', slug: 'autres'),
];

const visitor = LouUserContext.visitor;
const client = LouUserContext(connected: true, uid: 'u1', role: 'client', profilComplet: true, pays: 'CIV');
const clientAbobo = LouUserContext(
    connected: true, uid: 'u3', role: 'client', profilComplet: true, pays: 'CIV', ville: 'Abidjan', commune: 'Abobo');
const tech = LouUserContext(connected: true, uid: 'u2', role: 'technicien', profilComplet: true);

/// Source simulée (données de forme réelle) : aucune requête réseau.
class FakeProSource implements LouProSource {
  final Map<String, List<Map<String, dynamic>>> bySlug;
  final List<String> calls = [];
  Object? error;
  FakeProSource(this.bySlug);

  @override
  Future<List<Map<String, dynamic>>> fetchPros(LouServiceMatch service, String pays) async {
    calls.add('${service.category.slug}|$pays');
    final e = error;
    if (e != null) throw e;
    return [
      for (final p in bySlug[service.category.slug] ?? const <Map<String, dynamic>>[])
        if (p['pays'] == pays) p,
    ];
  }

  @override
  Future<List<LouCategory>> fetchCategories() async => cats;
}

Map<String, dynamic> pro(String id, String nom, String metier,
        {String pays = 'CIV', String? ville, String? commune, double note = 0, bool enLigne = false}) =>
    {
      'id': id,
      'nom_complet': nom,
      'metier_personnalise': metier,
      'pays': pays,
      'ville': ville,
      'commune': commune,
      'note_moyenne': note,
      'est_en_ligne': enLigne,
      'disponible': true,
    };

FakeProSource demoSource() => FakeProSource({
      'plomberie': [
        pro('p1', 'Koffi Yao', 'Plombier', ville: 'Abidjan', commune: 'Abobo', note: 4.5),
        pro('p2', 'Awa Traoré', 'Plombier', ville: 'Abidjan', commune: 'Cocody'),
        pro('p3', 'Paul Mbarga', 'Plombier', pays: 'CMR', ville: 'Douala', commune: 'Akwa'),
      ],
      'electricite': [pro('e1', 'Ibrahim Koné', 'Électricien', ville: 'Bouaké')],
    });

/// Serveur simulé : IA externe, préparation et exécution des actions.
class FakeBackend implements LouBackend {
  final List<Object> script = []; // LouReply ou LouException
  final List<List<Map<String, String>>> sentHistories = [];
  final List<LouAction> prepared = [];
  final List<LouAction> executed = [];
  Object? prepareResult;
  Object? executeResult;

  @override
  Future<LouReply> chat(List<LouMessage> history, {required String page}) async {
    sentHistories.add(history.where((m) => !m.isError).map((m) => m.toApi()).toList());
    final next = script.isEmpty ? const LouReply(text: 'ok', fromExternalAi: true) : script.removeAt(0);
    if (next is LouException) throw next;
    return next as LouReply;
  }

  @override
  Future<LouAction> prepare(LouAction action) async {
    prepared.add(action);
    final r = prepareResult;
    if (r is LouException) throw r;
    return LouAction(
      type: action.type,
      params: action.params,
      label: action.label,
      requiresAuth: true,
      requiresConfirmation: true,
      token: 'sig',
    );
  }

  @override
  Future<String> execute(LouAction action) async {
    executed.add(action);
    final r = executeResult;
    if (r is LouException) throw r;
    return "C'est fait.";
  }
}
