// Installation de l'application Web (PWA) : contrat commun.
//
// Sur le Web, l'implémentation s'appuie sur le pont `window.ongereInstall`
// défini dans web/index.html. Ailleurs (Android/iOS natifs, tests), rien
// n'est proposé : l'application est déjà installée.
import 'pwa_installer_stub.dart'
    if (dart.library.js_interop) 'pwa_installer_web.dart' as impl;

enum PwaInstallState {
  /// Ouverte depuis l'écran d'accueil ou déjà installée : aucune invitation.
  installed,

  /// Le navigateur propose son installation native.
  available,

  /// iPhone / iPad : installation manuelle via le menu Partager de Safari.
  iosHelp,

  /// Safari sur Mac (17+) : installation via Fichier > Ajouter au Dock.
  macSafariHelp,

  /// Rien à proposer : aucun bouton ne doit être affiché.
  unavailable,
}

abstract class PwaInstaller {
  PwaInstallState get state;

  /// Ouvre la fenêtre d'installation native. `true` si l'utilisateur accepte.
  Future<bool> prompt();

  /// Émet à chaque changement d'état (installation proposée, installée…).
  Stream<void> get changes;

  /// Signale que le bouton de la page est visible (masque la bannière du bas).
  void setInlineVisible(bool visible);

  factory PwaInstaller() => impl.createPwaInstaller();
}
