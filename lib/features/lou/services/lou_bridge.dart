import 'package:flutter/widgets.dart';

/// Canal entre Lou et les écrans existants, sans dépendance directe :
/// les écrans écoutent ces notifiers s'ils le souhaitent, et fonctionnent
/// exactement comme avant sinon.
class LouBridge {
  LouBridge._();

  /// Onglet du tableau de bord demandé par Lou (0 accueil, 1 messages,
  /// 2 suivi/missions, 3 profil). Remis à null après lecture.
  static final ValueNotifier<int?> tabRequest = ValueNotifier(null);

  /// Ouverture de la fiche « Modifier mon profil » demandée par Lou.
  static final ValueNotifier<int> editProfileRequest = ValueNotifier(0);

  /// Profil modifié par Lou : le tableau de bord recharge ses données.
  static final ValueNotifier<int> profileChanged = ValueNotifier(0);

  /// Champs à préremplir dans le formulaire de fin d'inscription.
  /// Valeurs fournies par l'utilisateur pendant la conversation uniquement.
  static final ValueNotifier<Map<String, String>?> profilePrefill = ValueNotifier(null);

  /// E-mail donné par l'utilisateur à Lou, proposé à l'écran de création de compte.
  static final ValueNotifier<String?> signupEmail = ValueNotifier(null);

  /// Message de demande préparé par Lou, prérempli (jamais envoyé) dans la
  /// prochaine discussion ouverte avec un professionnel. Consommé une fois.
  static String? requestDraft;

  static String? takeRequestDraft() {
    final d = requestDraft;
    requestDraft = null;
    return d;
  }

  /// Panneau de discussion ouvert (masque le bouton flottant).
  static final ValueNotifier<bool> chatOpen = ValueNotifier(false);

  /// Page courante, transmise à Lou comme contexte.
  static String currentPage = 'accueil';

  /// Efface toutes les données temporaires (fin de session Lou).
  static void clearSessionData() {
    profilePrefill.value = null;
    signupEmail.value = null;
    tabRequest.value = null;
    requestDraft = null;
  }
}

/// Observe la navigation pour fournir à Lou la page courante.
class LouRouteObserver extends NavigatorObserver {
  void _track(Route<dynamic>? route) {
    final name = route?.settings.name;
    if (name != null && name.isNotEmpty) {
      LouBridge.currentPage = name;
    } else if (route is PageRoute) {
      LouBridge.currentPage = 'page';
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _track(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _track(previousRoute);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _track(newRoute);
}
