import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:formelpro/features/lou/engine/lou_engine.dart';
import 'package:formelpro/features/lou/engine/platform_search.dart';
import 'package:formelpro/features/lou/screens/lou_chat_sheet.dart';
import 'package:formelpro/features/lou/services/lou_bridge.dart';
import 'package:formelpro/features/lou/services/lou_controller.dart';
import 'package:formelpro/features/lou/widgets/lou_launcher.dart';
import 'package:formelpro/screens/auth/choix_profil.dart';
import 'package:formelpro/screens/auth/reset_password_page.dart';
import 'package:formelpro/services/notification_router.dart';

import 'lou_test_support.dart';

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  late FakeBackend backend;
  late FakeProSource source;
  late LouController c;

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigatorKey,
      builder: (_, child) => LouLauncher(child: child!),
      home: const Scaffold(body: Center(child: Text('Accueil'))),
    ));
  }

  Future<void> openChat(WidgetTester tester) async {
    showLouChat(c);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const Key('lou_input')), text);
    await tester.tap(find.byKey(const Key('lou_send')));
    await tester.pumpAndSettle();
  }

  setUp(() {
    backend = FakeBackend();
    source = demoSource();
    final engine = LouEngine(search: PlatformSearch(source: source))..categories = cats;
    c = LouController(backend: backend, engine: engine, listenAuth: false);
    LouBridge.clearSessionData();
    LouBridge.chatOpen.value = false;
  });

  testWidgets('le bouton flottant est présent et se masque discussion ouverte', (tester) async {
    await pumpApp(tester);
    expect(find.byKey(const Key('lou_fab')), findsOneWidget);
    c.user = visitor;
    await openChat(tester);
    expect(LouBridge.chatOpen.value, isTrue);
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pumpAndSettle();
    expect(LouBridge.chatOpen.value, isFalse);
  });

  testWidgets('besoin → lieu → vrais professionnels affichés', (tester) async {
    await pumpApp(tester);
    c.user = visitor;
    await openChat(tester);
    expect(find.textContaining('Bonjour, je suis Lou'), findsOneWidget);

    await type(tester, 'mon robinet fuit');
    expect(find.text('mon robinet fuit'), findsOneWidget);
    expect(find.text('Peu importe'), findsOneWidget); // question sur le lieu

    await type(tester, 'Abobo');
    expect(find.byKey(const Key('lou_pro_p1')), findsOneWidget);
    expect(find.text('Koffi Yao'), findsOneWidget);
    expect(find.text('4.5'), findsOneWidget); // note réelle uniquement
    expect(find.text('Awa Traoré'), findsNothing); // pas à Abobo
    expect(backend.sentHistories, isEmpty); // aucune IA externe
  });

  testWidgets('recherche impossible : « Réessayer la recherche »', (tester) async {
    await pumpApp(tester);
    c.user = client;
    source.error = Exception('hors ligne');
    await openChat(tester);
    await type(tester, 'plombier à Abobo');
    expect(find.text('Réessayer la recherche'), findsOneWidget);

    source.error = null;
    await tester.tap(find.text('Réessayer la recherche'));
    await tester.pumpAndSettle();
    expect(find.text('Koffi Yao'), findsOneWidget);
  });

  testWidgets('navigation : ouvre la page de mot de passe existante', (tester) async {
    await pumpApp(tester);
    c.user = visitor;
    await openChat(tester);
    await type(tester, "j'ai oublié mon mot de passe");
    await tester.tap(find.text('Réinitialiser mon mot de passe'));
    await tester.pumpAndSettle();
    expect(find.byType(ResetPasswordPage), findsOneWidget);
    expect(LouBridge.chatOpen.value, isFalse); // le panneau a laissé la place
  });

  testWidgets('inscription guidée : parcours existant avec rôle et pays', (tester) async {
    await pumpApp(tester);
    c.user = visitor;
    await openChat(tester);
    await type(tester, 'je suis plombier, je veux proposer mes services');
    await type(tester, "Côte d'Ivoire");
    await tester.tap(find.text('Créer mon compte professionnel'));
    await tester.pumpAndSettle();
    final page = tester.widget<ChoixRolePage>(find.byType(ChoixRolePage));
    expect(page.preselectedRole, 'technicien');
    expect(page.paysCode, 'CIV');
  });

  testWidgets('onglets : « mes messages » demande l\'onglet Messages', (tester) async {
    await pumpApp(tester);
    c.user = client;
    await openChat(tester);
    await type(tester, 'où sont mes messages');
    await tester.tap(find.text('Ouvrir mes messages'));
    await tester.pumpAndSettle();
    expect(LouBridge.tabRequest.value, 1);
  });

  testWidgets('confirmation obligatoire : annuler ne fait rien, confirmer exécute', (tester) async {
    await pumpApp(tester);
    c.user = client;
    await openChat(tester);
    await type(tester, "j'habite maintenant à Cocody");
    await tester.tap(find.text('Mettre à jour mon profil'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmation'), findsOneWidget);
    expect(find.textContaining('Commune : Cocody'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(backend.executed, isEmpty);
    expect(find.textContaining("je n'ai rien fait"), findsOneWidget);

    await type(tester, "j'habite maintenant à Cocody");
    await tester.tap(find.text('Mettre à jour mon profil'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Confirmer'));
    await tester.pumpAndSettle();
    expect(backend.executed.single.params['commune'], 'Cocody');
    expect(find.text("C'est fait."), findsOneWidget);
  });
}
