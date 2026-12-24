import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Logo officiel OnGère (maison, repère et nom). Le nom faisant partie du
/// logo, ne pas l'écrire une seconde fois à côté.
///
/// Fichier : `assets/images/logo/logo_ongere.png`, dérivé sans retouche de
/// l'original `assets/images/logo/logo_OG.png` (voir tool/generate_logo_assets.ps1).
class OnGereLogo extends StatelessWidget {
  /// Hauteur affichée ; la largeur suit les proportions du logo (2:1).
  final double height;

  const OnGereLogo({super.key, this.height = 48});

  static const asset = 'assets/images/logo/logo_ongere.png';
  static const aspectRatio = 2.0;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'OnGère',
      image: true,
      child: Image.asset(
        asset,
        height: height,
        width: height * aspectRatio,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
        // Repli si l'image ne charge pas : jamais d'espace vide.
        errorBuilder: (_, __, ___) => SizedBox(
          height: height,
          child: FittedBox(
            child: Text(
              'OnGère',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w800,
                color: const Color(0xFF1E8E4A),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
