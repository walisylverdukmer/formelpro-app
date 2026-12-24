import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:formelpro/services/fcm_service.dart';

// Régression : écran gris après connexion Google sur Web.
// Sur Web, Firebase n'est jamais initialisé. Toute lecture de
// FirebaseMessaging.instance lève alors une exception « no Firebase App ».
// FcmService ne doit donc jamais y accéder tant que Firebase n'est pas prêt.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('sans Firebase initialisé, FirebaseMessaging.instance lève une exception',
      () {
    expect(Firebase.apps, isEmpty);
    expect(() => FirebaseMessaging.instance, throwsA(anything));
  });

  test('FcmService.instance est accessible sans Firebase ni Supabase', () {
    expect(() => FcmService.instance, returnsNormally);
  });

  test('FcmService.init ne lève aucune exception sans Firebase', () async {
    await expectLater(
      FcmService.instance.init(uid: 'u1', role: 'client', isPremium: false),
      completes,
    );
  });

  test('FcmService.dispose ne lève aucune exception sans Firebase', () async {
    await expectLater(FcmService.instance.dispose('u1'), completes);
  });
}
