import 'package:flutter/material.dart';

import 'package:formelpro/screens/auth/choix_profil.dart';
import 'package:formelpro/screens/auth/page_connexion_principale.dart';
import 'package:formelpro/screens/auth/reset_password_page.dart';
import 'package:formelpro/screens/booking/technician_selection_page.dart';
import 'package:formelpro/screens/dashboard/details_technicien.dart';
import 'package:formelpro/screens/dashboard/verification_documents_page.dart';
import 'package:formelpro/screens/payment/historique_transactions_page.dart';
import 'package:formelpro/screens/settings/notification_prefs_page.dart';
import 'package:formelpro/services/notification_router.dart';
import 'package:formelpro/widgets/notification_badge.dart';

import '../models/lou_action.dart';
import '../models/lou_context.dart';
import '../models/lou_pro.dart';
import 'lou_api.dart';
import 'lou_bridge.dart';

enum LouExecStatus { done, needsAuth, failed }

class LouExecResult {
  final LouExecStatus status;
  final String? message;
  const LouExecResult(this.status, [this.message]);

  static const done = LouExecResult(LouExecStatus.done);
  static const needsAuth = LouExecResult(LouExecStatus.needsAuth);
}

/// Exécute les actions guidées en réutilisant les écrans et routes existants.
/// Vérifie toujours, côté client, les conditions d'accès ; le serveur et la RLS
/// restent l'autorité pour toute donnée.
class LouActionExecutor {
  final LouBackend backend;
  const LouActionExecutor(this.backend);

  static const Map<String, int> _tabs = {
    'accueil': 0,
    'messages': 1,
    'demandes': 2,
    'missions': 2,
    'profil': 3,
    'modifier_profil': 3,
  };

  static const Set<String> _authPages = {
    'messages', 'demandes', 'missions', 'profil', 'modifier_profil', 'notifications',
    'preferences_notifications', 'paiements', 'verification_documents', 'completer_profil',
  };

  /// Vrai si l'action ne peut pas être faite dans l'état actuel (visiteur).
  static bool needsAuth(LouAction a, LouUserContext user) {
    if (user.connected) return false;
    if (a.requiresAuth) return true;
    if (a.type == 'prepare_request' || a.type == 'prefill_profile' || a.type == 'update_profile') {
      return true;
    }
    return a.type == 'open_page' && _authPages.contains(a.param('page'));
  }

  Future<LouExecResult> run(LouAction a, LouUserContext user, {List<LouPro> pros = const []}) async {
    if (needsAuth(a, user)) return LouExecResult.needsAuth;
    if (a.type == 'update_profile') return _updateProfile(a);
    final nav = navigatorKey.currentState;
    if (nav == null) return const LouExecResult(LouExecStatus.failed, 'Navigation indisponible.');

    switch (a.type) {
      case 'open_page':
        return _openPage(nav, a.param('page') ?? 'accueil', user);
      case 'search_service':
        return _openSearch(nav, a, user, pros);
      case 'prepare_request':
        if (user.isTechnicien) {
          return const LouExecResult(LouExecStatus.failed,
              'Cette action est réservée aux comptes clients.');
        }
        LouBridge.requestDraft = a.requestDraft;
        return _openSearch(nav, a, user, pros);
      case 'start_signup':
        return _startSignup(nav, a);
      case 'prefill_profile':
        if (user.profilComplet) {
          return const LouExecResult(LouExecStatus.failed, 'Votre inscription est déjà terminée.');
        }
        LouBridge.profilePrefill.value = {
          for (final e in a.params.entries)
            if (e.value is String && (e.value as String).trim().isNotEmpty) e.key: (e.value as String).trim(),
        };
        nav.popUntil((r) => r.isFirst);
        return LouExecResult.done;
      default:
        return const LouExecResult(LouExecStatus.failed, 'Action inconnue.');
    }
  }

  /// Modification exécutée par lou-action (session, signature et RLS
  /// vérifiées côté serveur). Aucune navigation nécessaire.
  Future<LouExecResult> _updateProfile(LouAction a) async {
    if (a.token == null) {
      return const LouExecResult(LouExecStatus.failed, 'Cette modification doit être redemandée à Lou.');
    }
    final msg = await backend.execute(a);
    LouBridge.profileChanged.value++;
    return LouExecResult(LouExecStatus.done, msg);
  }

  LouExecResult _openPage(NavigatorState nav, String page, LouUserContext user) {
    final tab = _tabs[page];
    if (tab != null && user.connected) {
      nav.popUntil((r) => r.isFirst);
      LouBridge.tabRequest.value = tab;
      if (page == 'modifier_profil') LouBridge.editProfileRequest.value++;
      return LouExecResult.done;
    }
    final accent = user.accent;
    Widget? screen;
    switch (page) {
      case 'accueil':
      case 'completer_profil':
        nav.popUntil((r) => r.isFirst);
        return LouExecResult.done;
      case 'connexion':
        screen = const PageConnexionPrincipale();
      case 'inscription':
        screen = const ChoixProfilPage();
      case 'devenir_prestataire':
        screen = const ChoixProfilPage(preselectedRole: 'technicien');
      case 'mot_de_passe':
        screen = const ResetPasswordPage();
      case 'paiements':
        screen = HistoriqueTransactionsPage(accentColor: accent);
      case 'verification_documents':
        if (!user.isTechnicien) {
          return const LouExecResult(LouExecStatus.failed, 'Cette page concerne les professionnels.');
        }
        screen = VerificationDocumentsPage(accentColor: accent);
      case 'preferences_notifications':
        screen = NotificationPrefsPage(uid: user.uid ?? '', accentColor: accent);
      case 'notifications':
        final ctx = nav.context;
        NotificationBadge.openSheet(ctx);
        return LouExecResult.done;
    }
    if (screen == null) return const LouExecResult(LouExecStatus.failed, 'Page introuvable.');
    final target = screen;
    nav.push(MaterialPageRoute(
      settings: RouteSettings(name: page),
      builder: (_) => target,
    ));
    return LouExecResult.done;
  }

  LouExecResult _openSearch(NavigatorState nav, LouAction a, LouUserContext user, List<LouPro> pros) {
    final id = a.param('categorie_id');
    final nom = a.param('categorie_nom');
    if (id == null || nom == null) {
      return const LouExecResult(LouExecStatus.failed, 'Métier introuvable.');
    }
    nav.push(MaterialPageRoute(
      settings: const RouteSettings(name: 'recherche'),
      builder: (_) => TechnicianSelectionPage(
        categoryName: nom,
        categoryId: id,
        pays: user.pays,
        accentColor: user.accent,
        clientId: user.uid,
        // Résultats déjà trouvés par Lou (rattachement métier fiable).
        initialTechnicians: pros.isEmpty ? null : [for (final p in pros) p.raw],
      ),
    ));
    return LouExecResult.done;
  }

  /// Fiche existante d'un professionnel trouvé par Lou.
  void openPro(LouPro pro, LouUserContext user) {
    navigatorKey.currentState?.push(MaterialPageRoute(
      settings: const RouteSettings(name: 'fiche_professionnel'),
      builder: (_) => DetailsTechnicien(tech: pro.raw, accentColor: user.accent),
    ));
  }

  LouExecResult _startSignup(NavigatorState nav, LouAction a) {
    final role = a.param('role') == 'technicien' ? 'technicien' : 'client';
    final pays = a.param('pays');
    final email = a.param('email');
    if (email != null) LouBridge.signupEmail.value = email;
    final Widget screen = (pays == 'CIV' || pays == 'CMR')
        ? ChoixRolePage(paysCode: pays!, preselectedRole: role)
        : ChoixProfilPage(preselectedRole: role);
    nav.push(MaterialPageRoute(
      settings: const RouteSettings(name: 'inscription'),
      builder: (_) => screen,
    ));
    return LouExecResult.done;
  }
}
