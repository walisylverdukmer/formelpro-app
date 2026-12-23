// Vérification sur les VRAIES données OnGère, en lecture seule, avec la clé
// publique (anon) : la RLS s'applique comme pour un visiteur.
// N'affiche que des comptages (aucune donnée personnelle).
// Désactivé par défaut. Lancer :
//   flutter test test/lou/live --dart-define=LOU_LIVE=true \
//     --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
import 'package:flutter_test/flutter_test.dart';
import 'package:formelpro/features/lou/engine/lou_engine.dart';
import 'package:formelpro/features/lou/engine/platform_search.dart';
import 'package:formelpro/features/lou/models/lou_context.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const live = bool.fromEnvironment('LOU_LIVE');
const url = String.fromEnvironment('SUPABASE_URL');
const key = String.fromEnvironment('SUPABASE_ANON_KEY');

void main() {
  late LouEngine engine;
  late Set<String> knownIds;

  setUpAll(() async {
    if (!live) return;
    final db = SupabaseClient(url, key);
    engine = LouEngine(search: PlatformSearch(source: SupabaseProSource(db)));
    await engine.loadCategories();
    final rows = await db.from('utilisateurs').select('id').eq('role', 'technicien').limit(500);
    knownIds = {for (final r in rows) r['id'] as String};
  });

  Future<void> scenario(List<String> turns, {String expectSlug = ''}) async {
    engine.reset();
    var r = await engine.process(turns.first, LouUserContext.visitor);
    for (final t in turns.skip(1)) {
      r = await engine.process(t, LouUserContext.visitor);
    }
    final ids = r.pros.map((p) => p.id).toList();
    // ignore: avoid_print
    print('${turns.join(' → ')} : ${engine.ctx.service?.category.slug} · '
        '${r.pros.length} affichés / ${engine.ctx.lastTotal} dans le pays');
    if (expectSlug.isNotEmpty) expect(engine.ctx.service?.category.slug, expectSlug);
    expect(ids.every(knownIds.contains), isTrue, reason: 'aucun profil inventé');
  }

  test('catégories réelles chargées', () {
    expect(engine.categories.length, greaterThanOrEqualTo(20));
  }, skip: !live);

  test('plombier → Abidjan', () async {
    await scenario(['Je cherche un plombier', 'Abidjan'], expectSlug: 'plomberie');
    expect(engine.ctx.lastTotal, greaterThan(0));
  }, skip: !live);

  test('plus de courant à Yamoussoukro', () async {
    await scenario(["Je n'ai plus de courant à Yamoussoukro"], expectSlug: 'electricite');
  }, skip: !live);

  test('voiture → Douala (Cameroun)', () async {
    await scenario(['Ma voiture ne démarre plus', 'Douala'], expectSlug: 'mecanique');
  }, skip: !live);

  test('clim à Bouaké', () async {
    await scenario(['ma clim ne refroidit plus à Bouaké'], expectSlug: 'climatisation');
  }, skip: !live);

  test('bouteille de gaz, peu importe', () async {
    await scenario(['bouteille de gaz', 'Abidjan'], expectSlug: 'gaz');
  }, skip: !live);
}
