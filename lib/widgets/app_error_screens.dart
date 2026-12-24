import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'ongere_logo.dart';

// =============================================================================
// ERREUR CHARGEMENT PROFIL — session valide mais profil non récupéré
// (réseau, délai dépassé, RLS). Utilisé par AuthGate.
// =============================================================================
class ProfilErreurScreen extends StatelessWidget {
  const ProfilErreurScreen({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off_rounded, size: 48, color: Color(0xFFE67E22)),
              const SizedBox(height: 20),
              Text(
                "Impossible de charger votre profil",
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                    fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white),
              ),
              const SizedBox(height: 8),
              Text(
                "Vérifiez votre connexion internet puis réessayez.",
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(fontSize: 14, color: Colors.white70, height: 1.6),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: onRetry,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFE67E22),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text("Réessayer"),
              ),
              TextButton(
                onPressed: _signOut,
                child: Text("Se déconnecter",
                    style: GoogleFonts.inter(color: Colors.white54, fontSize: 13)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _signOut() async {
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (e) {
      debugPrint('ProfilErreurScreen.signOut: $e');
    }
  }
}

// =============================================================================
// ERREUR D'AFFICHAGE (release) — remplace le rectangle gris par défaut de
// ErrorWidget. Volontairement sans dépendance au thème ni à MaterialApp :
// peut être inséré n'importe où dans l'arbre.
// =============================================================================
class ErreurAffichage extends StatelessWidget {
  const ErreurAffichage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Color(0xFF0F172A),
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            "Une erreur d'affichage est survenue.\nVeuillez recharger la page.",
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// ERREUR DE DÉMARRAGE — l'initialisation (Supabase) a échoué avant l'affichage
// de l'application. Application autonome : MaterialApp propre, sans réseau.
// =============================================================================
class DemarrageErreurApp extends StatelessWidget {
  const DemarrageErreurApp({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OnGère',
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const OnGereLogo(height: 72),
                const SizedBox(height: 28),
                Text(
                  "Impossible d'ouvrir OnGère pour le moment",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                      fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white),
                ),
                const SizedBox(height: 8),
                Text(
                  "Vérifiez votre connexion Internet puis réessayez.",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(fontSize: 14, color: Colors.white70, height: 1.6),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: onRetry,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE67E22),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text("Réessayer"),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
