import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:formelpro/widgets/ongere_logo.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'package:formelpro/screens/auth/google_onboarding_page.dart';
import 'package:formelpro/screens/auth/page_connexion_principale.dart';
import 'package:formelpro/screens/complete_profil_page.dart';
import 'package:formelpro/screens/dashboard/main_dashboard.dart';
import 'package:formelpro/screens/public/landing_page.dart';
import 'package:formelpro/screens/splash_screen.dart';
import 'package:formelpro/services/fcm_service.dart';
import 'package:formelpro/services/notification_router.dart';
import 'package:formelpro/widgets/app_error_screens.dart';
import 'package:formelpro/features/lou/services/lou_bridge.dart';
import 'package:formelpro/features/lou/widgets/lou_launcher.dart';

// Handler des messages reçus quand l'app est en arrière-plan / fermée
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  // Le message est affiché automatiquement par FCM en notification système
}

Future<void> main() async {
  const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://elsweibfytmvaeasekaf.supabase.co',
  );
  const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImVsc3dlaWJmeXRtdmFlYXNla2FmIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzMwMTA1NjIsImV4cCI6MjA4ODU4NjU2Mn0.jpmz7n0BXmEtneTvl2aHVhhqkfqC_vrvqJDe_NiDo4o',
  );

  debugPrint('[Config] Supabase URL: $supabaseUrl');
  debugPrint('[Config] Clé anon: ${supabaseAnonKey.substring(0, 20)}...');

  WidgetsFlutterBinding.ensureInitialized();
  _installErrorHandlers();

  // Firebase (FCM) : mobile uniquement. Sur Web, aucune initialisation Firebase
  // (pas de firebase_options.dart) — FcmService se désactive via isSupported.
  // Un échec ici (ex. google-services.json absent) ne doit pas bloquer l'app.
  if (!kIsWeb) {
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
    } catch (e) {
      debugPrint('[Firebase] initialisation impossible, push désactivées : $e');
    }
  }

  await _startApp(supabaseUrl, supabaseAnonKey);
}

const _initTimeout = Duration(seconds: 12);

// Supabase restaure la session et, au retour d'une connexion Google,
// échange le code d'autorisation (appel réseau). Délai borné et erreur
// affichée avec « Réessayer » : l'ouverture ne reste jamais bloquée en silence.
Future<void> _startApp(String url, String anonKey) async {
  try {
    await Supabase.initialize(
      url: url,
      anonKey: anonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
    ).timeout(_initTimeout);
  } on TimeoutException {
    // Initialisation lente (réseau) : le client est déjà créé, la session se
    // finalise en arrière-plan et l'entrée Web suit ses changements.
    debugPrint('[Supabase] initialisation lente, poursuite en arrière-plan');
  } catch (e) {
    debugPrint('[Supabase] initialisation impossible : $e');
    runApp(DemarrageErreurApp(onRetry: () => _startApp(url, anonKey)));
    return;
  }
  runApp(const FormelProApp());
}

// Journalise les erreurs au lieu de les laisser silencieuses, et remplace en
// release le rectangle gris par défaut par un message lisible.
void _installErrorHandlers() {
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    if (kReleaseMode) {
      debugPrint('[FlutterError] ${details.exceptionAsString()}\n${details.stack}');
    }
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('[Erreur non gérée] $error\n$stack');
    return true;
  };
  if (kReleaseMode) {
    ErrorWidget.builder = (details) => const ErreurAffichage();
  }
}

final _louRouteObserver = LouRouteObserver();

class FormelProApp extends StatefulWidget {
  const FormelProApp({super.key});

  @override
  State<FormelProApp> createState() => _FormelProAppState();
}

class _FormelProAppState extends State<FormelProApp> with WidgetsBindingObserver {
  // Resolves the initial widget based on the web URL path.
  // On mobile, always returns AuthGate (no URL routing).
  Widget get _home => kIsWeb ? const _WebEntry() : const SplashScreen();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (FcmService.isSupported) _setupFCMRouting();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Aucun setState ici — rebuilder l'arbre entier sur resume provoquerait un écran noir.
    // Supabase reconnecte automatiquement. PresenceService gère est_en_ligne.
    debugPrint('[AppLifecycle] $state');
  }

  Future<void> _setupFCMRouting() async {
    try {
      // Background tap (app en mémoire, non au premier plan)
      FirebaseMessaging.onMessageOpenedApp.listen((message) {
        routeFromNotification(message.data);
      });

      // Tap depuis app fermée — stocker pour consommation après login
      final initialMessage =
          await FirebaseMessaging.instance.getInitialMessage();
      if (initialMessage != null) {
        pendingNotificationData = initialMessage.data;
      }
    } catch (e) {
      debugPrint('[FCM] routage notifications indisponible : $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OnGère',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      navigatorObservers: [_louRouteObserver],
      // Assistant Lou : bouton flottant disponible sur toutes les pages.
      builder: (context, child) =>
          LouLauncher(child: child ?? const SizedBox.shrink()),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('fr', 'FR')],
      locale: const Locale('fr', 'FR'),
      theme: ThemeData(
        useMaterial3: true,
        textTheme: GoogleFonts.interTextTheme(ThemeData.light().textTheme),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1E293B),
          primary: const Color(0xFFE67E22),
          secondary: const Color(0xFF1E293B),
        ),
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
      ),
      home: _home,
    );
  }
}

// =============================================================================
// ENTRÉE WEB — page publique ou espace connecté selon la session, y compris
// quand la connexion Google se termine après l'affichage (réseau lent).
// =============================================================================
class _WebEntry extends StatelessWidget {
  const _WebEntry();

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, _) {
        if (auth.currentSession != null) return const AuthGate();
        return switch (Uri.base.path) {
          '/' || '' => const LandingPage(),
          '/login' => const PageConnexionPrincipale(),
          _ => const AuthGate(),
        };
      },
    );
  }
}

// =============================================================================
// AUTHGATE — Gère la persistance de connexion et l'abonnement FCM
// StatefulWidget obligatoire pour mémoriser la future du profil et éviter
// un re-fetch Supabase (+ flash LoadingScreen) à chaque rebuild parent.
// =============================================================================
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  Future<Map<String, dynamic>?>? _profileFuture;
  String? _cachedUserId;

  static const _profileTimeout = Duration(seconds: 15);

  // Retourne la future mémorisée si l'userId n'a pas changé.
  // Crée une nouvelle requête uniquement au premier appel ou après logout/re-login.
  Future<Map<String, dynamic>?> _getOrFetchProfile(String userId) {
    if (_profileFuture != null && _cachedUserId == userId) {
      return _profileFuture!;
    }
    _cachedUserId = userId;
    _profileFuture = _fetchProfile(userId);
    return _profileFuture!;
  }

  Future<Map<String, dynamic>?> _fetchProfile(String userId) async {
    final data = await Supabase.instance.client
        .from('utilisateurs')
        .select('role, pays, a_complete_profil, is_premium')
        .eq('id', userId)
        .maybeSingle()
        .timeout(_profileTimeout);
    if (data != null) _initNotifications(userId, data);
    return data;
  }

  // Lancée une seule fois par chargement de profil — jamais depuis build().
  // Sans effet sur Web ou si Firebase n'est pas initialisé.
  void _initNotifications(String userId, Map<String, dynamic> data) {
    if (!FcmService.isSupported) return;
    unawaited(FcmService.instance.init(
      uid: userId,
      role: _role(data),
      isPremium: data['is_premium'] == true,
    ));
  }

  void _retryProfile() {
    setState(() {
      _profileFuture = null;
      _cachedUserId = null;
    });
  }

  static String _role(Map<String, dynamic> data) {
    final role = data['role'];
    return role is String && role.isNotEmpty ? role : 'client';
  }

  static String _pays(Map<String, dynamic> data) {
    final pays = data['pays'];
    return pays is String && pays.isNotEmpty ? pays : 'CIV';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _LoadingScreen();
        }

        final session = snapshot.data?.session ??
            Supabase.instance.client.auth.currentSession;

        if (session == null) {
          // Reset cache pour forcer un re-fetch au prochain login
          _profileFuture = null;
          _cachedUserId = null;
          return const PageConnexionPrincipale();
        }

        return FutureBuilder<Map<String, dynamic>?>(
          future: _getOrFetchProfile(session.user.id),
          builder: (context, profileSnapshot) {
            if (profileSnapshot.connectionState == ConnectionState.waiting) {
              return const _LoadingScreen();
            }

            if (profileSnapshot.hasError) {
              // Session valide mais profil illisible (réseau, délai, RLS) :
              // proposer de réessayer plutôt que renvoyer vers la connexion.
              debugPrint("AuthGate erreur profil: ${profileSnapshot.error}");
              return ProfilErreurScreen(onRetry: _retryProfile);
            }

            final data = profileSnapshot.data;

            if (data == null) {
              // Connecté mais sans fiche utilisateur (Google, ou inscription
              // e-mail interrompue) : on crée le profil au lieu de renvoyer
              // vers la connexion, ce qui bouclait.
              return const GoogleOnboardingPage();
            }

            final bool aCompleteProfil = data['a_complete_profil'] == true;

            if (aCompleteProfil) {
              return const MainDashboardPage();
            } else {
              return CompleteProfilPage(
                role: _role(data),
                paysCode: _pays(data),
              );
            }
          },
        );
      },
    );
  }
}

// =============================================================================
// LOADING SCREEN
// =============================================================================
class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const OnGereLogo(height: 80),
            const SizedBox(height: 28),
            const CircularProgressIndicator(color: Color(0xFFE67E22), strokeWidth: 3),
            const SizedBox(height: 20),
            Text(
              "Chargement en cours…",
              style: GoogleFonts.inter(color: Colors.white70, fontSize: 14, letterSpacing: 0.5),
            ),
          ],
        ),
      ),
    );
  }
}
