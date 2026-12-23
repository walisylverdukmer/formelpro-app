// Scénario connecté en conditions réelles avec le compte dédié « Test Lou »
// (test-lou@example.com, aucune donnée personnelle réelle). Ne touche qu'à
// ce compte ; remet sa commune d'origine à la fin.
// Désactivé par défaut. Lancer avec, en plus des clés publiques :
//   --dart-define=LOU_LIVE=true --dart-define=LOU_TEST_EMAIL=... --dart-define=LOU_TEST_PASSWORD=...
import 'package:flutter_test/flutter_test.dart';
import 'package:formelpro/features/lou/engine/lou_engine.dart';
import 'package:formelpro/features/lou/engine/platform_search.dart';
import 'package:formelpro/features/lou/models/lou_action.dart';
import 'package:formelpro/features/lou/models/lou_context.dart';
import 'package:formelpro/features/lou/models/lou_message.dart';
import 'package:formelpro/features/lou/models/lou_reply.dart';
import 'package:formelpro/features/lou/services/lou_action_executor.dart';
import 'package:formelpro/features/lou/services/lou_api.dart';
import 'package:formelpro/features/lou/services/lou_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const live = bool.fromEnvironment('LOU_LIVE');
const url = String.fromEnvironment('SUPABASE_URL');
const key = String.fromEnvironment('SUPABASE_ANON_KEY');
const email = String.fromEnvironment('LOU_TEST_EMAIL');
const password = String.fromEnvironment('LOU_TEST_PASSWORD');

void main() {
  late SupabaseClient db;
  late LouController c;
  late String uid;

  Future<Map<String, dynamic>> profile() => db
      .from('utilisateurs')
      .select('role, pays, a_complete_profil, prenom, ville, commune')
      .eq('id', uid)
      .single();

  Future<LouMessage> say(String text) async {
    await c.send(text);
    return c.messages.last;
  }

  // ignore: avoid_print
  void log(String s) => print(s);

  setUpAll(() async {
    if (!live) return;
    db = SupabaseClient(url, key, authOptions: const AuthClientOptions(autoRefreshToken: false));
    final res = await db.auth.signInWithPassword(email: email, password: password);
    uid = res.user!.id;
    final engine = LouEngine(search: PlatformSearch(source: SupabaseProSource(db)));
    await engine.loadCategories();
    c = LouController(backend: SupabaseLouBackend(db), engine: engine, listenAuth: false)
      ..user = LouUserContext.fromProfile(uid, await profile());
  });

  test('connexion : contexte réel chargé', () async {
    expect(c.user.connected, isTrue);
    expect(c.user.profilComplet, isTrue);
    c.open();
    log('accueil : ${c.messages.single.text}');
    expect(c.messages.single.text, contains('Test'));
  }, skip: !live);

  test('recherche : commune du profil utilisée, vrais profils', () async {
    final m = await say("je n'ai plus de courant");
    log('recherche : ${m.text} (${m.pros.length} cartes)');
    expect(c.engine.ctx.service?.category.slug, 'electricite');
    expect(c.engine.ctx.asked.isEmpty, isTrue, reason: 'le lieu n\'est pas redemandé');
    expect(m.action?.type, 'search_service');
  }, skip: !live);

  test('préparation de demande : brouillon réel, confirmation exigée', () async {
    c.reset();
    await say('mon robinet fuit à Cocody, c\'est urgent');
    final m = await say('préparer ma demande');
    final a = m.action!;
    log('demande : ${a.type} ${a.params}');
    expect(a.type, 'prepare_request');
    expect(a.mustConfirm, isTrue);
    expect(a.params['commune'], 'Cocody');
    expect(a.requestDraft, contains('Cocody'));
  }, skip: !live);

  test('navigation : actions vers les écrans du compte', () async {
    c.reset();
    final pages = <String?>[];
    for (final t in ['où sont mes messages', 'je veux voir mes demandes', 'mes notifications', 'modifier mon profil']) {
      pages.add((await say(t)).action?.param('page'));
    }
    log('navigation : $pages');
    expect(pages, ['messages', 'demandes', 'notifications', 'modifier_profil']);
  }, skip: !live);

  test('modification du profil : refus puis confirmation, écrite en base', () async {
    c.reset();
    final m = await say("j'habite maintenant à Cocody");
    expect(m.action?.type, 'update_profile');

    LouAction? shown;
    await c.runAction(m, (a) async {
      shown = a;
      return false; // refus
    });
    expect(shown?.token, isNotNull, reason: 'validée et signée par lou-action');
    expect((await profile())['commune'], 'Plateau', reason: 'refus : rien écrit');

    final m2 = await say("j'habite maintenant à Cocody");
    final r = await c.runAction(m2, (_) async => true);
    log('modification : ${r?.status} « ${c.messages.last.text} »');
    expect(r?.status, LouExecStatus.done);
    expect((await profile())['commune'], 'Cocody');

    // Remise à l'état d'origine, toujours via Lou et avec confirmation.
    final m3 = await say("j'habite maintenant à Plateau");
    await c.runAction(m3, (_) async => true);
    expect((await profile())['commune'], 'Plateau');
  }, skip: !live);

  test('serveur : champ interdit refusé, signature falsifiée refusée', () async {
    final backend = SupabaseLouBackend(db);
    await expectLater(
      backend.prepare(const LouAction(type: 'update_profile', params: {'is_admin': true, 'role': 'technicien'}, label: 'x')),
      throwsA(isA<LouException>()),
    );
    final ok = await backend.prepare(const LouAction(type: 'update_profile', params: {'commune': 'Plateau'}, label: 'x'));
    final forged = LouAction(type: ok.type, params: const {'commune': 'Yopougon'}, label: 'x', token: ok.token);
    await expectLater(backend.execute(forged), throwsA(isA<LouException>()));
    expect((await profile())['commune'], 'Plateau');
    final p = await db.from('utilisateurs').select('role, is_admin').eq('id', uid).single();
    expect(p, {'role': 'client', 'is_admin': false});
  }, skip: !live);

  test('déconnexion : actions de compte refusées, conversation effacée', () async {
    final m = await say("j'habite maintenant à Cocody");
    await db.auth.signOut();
    final r = await c.runAction(m, (_) async => true);
    log('après déconnexion : ${r?.status} « ${c.messages.last.text} »');
    expect(r?.status, LouExecStatus.failed);
    c.reset();
    expect(c.messages, isEmpty);
    expect(c.engine.ctx.service, isNull);
  }, skip: !live);
}
