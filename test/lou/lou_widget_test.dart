import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:formelpro/features/lou/models/lou_action.dart';
import 'package:formelpro/features/lou/models/lou_reply.dart';
import 'package:formelpro/features/lou/screens/lou_chat_sheet.dart';
import 'package:formelpro/features/lou/services/lou_bridge.dart';
import 'package:formelpro/features/lou/services/lou_controller.dart';
import 'package:formelpro/features/lou/widgets/lou_launcher.dart';
import 'package:formelpro/screens/auth/choix_profil.dart';
import 'package:formelpro/screens/auth/reset_password_page.dart';
import 'package:formelpro/services/notification_router.dart';

import 'lou_controller_test.dart' show FakeBackend;
import 'lou_local_engine_test.dart' show cats, client, visitor;

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  late FakeBackend backend;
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

  setUp(() {
    backend = FakeBackend();
    c = LouController(backend: backend, listenAuth: false)..categories = cats;
    LouBridge.clearSessionData();
    LouBridge.chatOpen.value = false;
  });

  testWidgets('le bouton flottant est présent et se masque discussion ouverte', (tester) async {
    await pumpApp(tester);
    expect(find.byKey(const Key('lou_fab')), findsOneWidget);
    c.user = visitor;
    await openChat(tester);
    expect(LouBridge.chatOpen.value, isTrue);
    expect(find.text('Lou'), findsWidgets);
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pumpAndSettle();
    expect(LouBridge.chatOpen.value, isFalse);
  });

  testWidgets('conversation : saisie, envoi, réponse et suggestions', (tester) async {
    await pumpApp(tester);
    c.user = visitor;
    backend.script.add(const LouReply(
      text: 'Vous cherchez un plombier ?',
      suggestions: ["Oui, c'est urgent"],
    ));
    await openChat(tester);
    expect(find.textContaining('Bonjour, je suis Lou'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('lou_input')), 'mon robinet fuit');
    await tester.tap(find.byKey(const Key('lou_send')));
    await tester.pumpAndSettle();
    expect(find.text('mon robinet fuit'), findsOneWidget);
    expect(find.text('Vous cherchez un plombier ?'), findsOneWidget);

    backend.script.add(const LouReply(text: 'Dans quel quartier ?'));
    await tester.tap(find.text("Oui, c'est urgent"));
    await tester.pumpAndSettle();
    expect(find.text('Dans quel quartier ?'), findsOneWidget);
  });

  testWidgets('erreur hors connexion : bouton Réessayer', (tester) async {
    await pumpApp(tester);
    c.user = client;
    backend.script.add(const LouException(LouErrorKind.offline, 'Connexion impossible.'));
    await openChat(tester);
    await tester.enterText(find.byKey(const Key('lou_input')), 'blorp');
    await tester.tap(find.byKey(const Key('lou_send')));
    await tester.pumpAndSettle();
    expect(find.text('Réessayer'), findsOneWidget);

    backend.script.add(const LouReply(text: 'Me revoilà.'));
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('Me revoilà.'), findsOneWidget);
    expect(find.text('Réessayer'), findsNothing);
  });

  testWidgets('navigation : ouvre la page de mot de passe existante', (tester) async {
    await pumpApp(tester);
    c.user = visitor;
    backend.script.add(const LouReply(
      text: 'Je vous ouvre la page.',
      action: LouAction(type: 'open_page', params: {'page': 'mot_de_passe'}, label: 'Réinitialiser mon mot de passe'),
    ));
    await openChat(tester);
    await tester.enterText(find.byKey(const Key('lou_input')), "j'ai oublié mon mot de passe");
    await tester.tap(find.byKey(const Key('lou_send')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Réinitialiser mon mot de passe'));
    await tester.pumpAndSettle();
    expect(find.byType(ResetPasswordPage), findsOneWidget);
    expect(LouBridge.chatOpen.value, isFalse); // le panneau a laissé la place
  });

  testWidgets('inscription guidée : ouvre le parcours existant avec le rôle', (tester) async {
    await pumpApp(tester);
    c.user = visitor;
    backend.script.add(const LouReply(
      text: 'Créons votre compte.',
      action: LouAction(type: 'start_signup', params: {'role': 'technicien'}, label: 'Créer mon compte professionnel'),
    ));
    await openChat(tester);
    await tester.enterText(find.byKey(const Key('lou_input')), 'je suis plombier');
    await tester.tap(find.byKey(const Key('lou_send')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Créer mon compte professionnel'));
    await tester.pumpAndSettle();
    final page = tester.widget<ChoixProfilPage>(find.byType(ChoixProfilPage));
    expect(page.preselectedRole, 'technicien');
  });

  testWidgets('onglets : « mes messages » demande l\'onglet Messages', (tester) async {
    await pumpApp(tester);
    c.user = client;
    backend.script.add(const LouReply(
      text: 'Voici vos messages.',
      action: LouAction(type: 'open_page', params: {'page': 'messages'}, label: 'Ouvrir mes messages', requiresAuth: true),
    ));
    await openChat(tester);
    await tester.enterText(find.byKey(const Key('lou_input')), 'où sont mes messages');
    await tester.tap(find.byKey(const Key('lou_send')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ouvrir mes messages'));
    await tester.pumpAndSettle();
    expect(LouBridge.tabRequest.value, 1);
  });

  testWidgets('confirmation obligatoire : annuler ne fait rien', (tester) async {
    await pumpApp(tester);
    c.user = client;
    backend.script.add(const LouReply(
      text: 'Je mets à jour votre commune ?',
      action: LouAction(
        type: 'update_profile',
        params: {'commune': 'Cocody'},
        label: 'Mettre à jour : commune',
        requiresConfirmation: true,
        token: 'sig',
      ),
    ));
    await openChat(tester);
    await tester.enterText(find.byKey(const Key('lou_input')), "j'habite maintenant à Cocody");
    await tester.tap(find.byKey(const Key('lou_send')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mettre à jour : commune'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmation'), findsOneWidget);
    expect(find.textContaining('Commune : Cocody'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(backend.executed, isEmpty);
    expect(find.textContaining("je n'ai rien fait"), findsOneWidget);

    // Nouvelle proposition, cette fois confirmée.
    backend.script.add(const LouReply(
      text: 'On réessaie ?',
      action: LouAction(type: 'update_profile', params: {'commune': 'Cocody'}, label: 'Confirmer la commune', token: 'sig'),
    ));
    await tester.enterText(find.byKey(const Key('lou_input')), 'oui finalement');
    await tester.tap(find.byKey(const Key('lou_send')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmer la commune'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Confirmer'));
    await tester.pumpAndSettle();
    expect(backend.executed.single.params, {'commune': 'Cocody'});
    expect(find.text("C'est fait."), findsOneWidget);
  });
}
