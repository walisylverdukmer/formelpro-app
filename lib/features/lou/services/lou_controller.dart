import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/lou_action.dart';
import '../models/lou_context.dart';
import '../models/lou_message.dart';
import '../models/lou_reply.dart';
import 'lou_action_executor.dart';
import 'lou_api.dart';
import 'lou_bridge.dart';
import 'lou_local_engine.dart';

/// Session de conversation avec Lou.
///
/// Mémoire de session uniquement : messages, besoin et actions vivent dans
/// cet objet, en mémoire. Rien n'est écrit sur l'appareil ni en base. La
/// session est effacée après [idleTimeout] d'inactivité, à la déconnexion, à
/// la fermeture de l'application ou sur « Nouvelle conversation ».
class LouController extends ChangeNotifier {
  LouController({
    LouBackend? backend,
    this.engine = const LouLocalEngine(),
    DateTime Function()? clock,
    bool listenAuth = true,
  })  : backend = backend ?? SupabaseLouBackend(),
        _clock = clock ?? DateTime.now {
    if (listenAuth) _listenAuth();
  }

  static LouController? _instance;
  static LouController get instance => _instance ??= LouController();

  static const idleTimeout = Duration(minutes: 30);
  static const maxMessages = 40;

  final LouBackend backend;
  final LouLocalEngine engine;
  final DateTime Function() _clock;
  late final LouActionExecutor executor = LouActionExecutor(backend);

  final List<LouMessage> _messages = [];
  List<LouMessage> get messages => List.unmodifiable(_messages);

  bool _loading = false;
  bool get loading => _loading;

  LouUserContext user = LouUserContext.visitor;
  List<LouCategory> categories = const [];
  DateTime? _lastActivity;
  int _seq = 0;
  StreamSubscription<AuthState>? _authSub;

  // ─── Session ────────────────────────────────────────────────────────────────

  /// À appeler à l'ouverture du panneau : purge une session expirée et
  /// accueille l'utilisateur.
  void open() {
    expireIfIdle();
    if (_messages.isEmpty) _addLou(_welcome());
  }

  void expireIfIdle() {
    final last = _lastActivity;
    if (last != null && _clock().difference(last) > idleTimeout) reset(notify: false);
  }

  void reset({bool notify = true}) {
    _messages.clear();
    _lastActivity = null;
    _loading = false;
    LouBridge.clearSessionData();
    if (notify) notifyListeners();
  }

  LouReply _welcome() {
    if (!user.connected) {
      return const LouReply(
        text: "Bonjour, je suis Lou ! Je vous aide à trouver le bon professionnel "
            "ou à créer votre compte. De quoi avez-vous besoin aujourd'hui ?",
        suggestions: ['Mon robinet fuit', 'Une bouteille de gaz', 'Je veux proposer mes services', 'Créer un compte'],
      );
    }
    final hi = user.prenom != null ? 'Bonjour ${user.prenom} !' : 'Bonjour !';
    if (!user.profilComplet) {
      return LouReply(
        text: '$hi Il reste quelques informations pour terminer votre inscription. Je peux vous guider ?',
        suggestions: const ['Oui, guide-moi', 'À quoi sert chaque champ ?'],
      );
    }
    if (user.isTechnicien) {
      return LouReply(
        text: '$hi Que puis-je faire pour vous ?',
        suggestions: const ['Voir mes missions', 'Modifier mon profil', 'Vérifier mes documents', 'Mes messages'],
      );
    }
    return LouReply(
      text: "$hi De quoi avez-vous besoin aujourd'hui ?",
      suggestions: const ["Je n'ai plus de courant", 'Une bouteille de gaz', 'Voir mes demandes', 'Mes messages'],
    );
  }

  // ─── Conversation ───────────────────────────────────────────────────────────

  Future<void> send(String raw) async {
    final text = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text.isEmpty || _loading) return;
    expireIfIdle();
    _messages.add(LouMessage(id: _id(), author: LouAuthor.user,
        text: text.length > 800 ? text.substring(0, 800) : text));
    _touch();
    await _ask(text);
  }

  /// Renvoie la question qui a échoué (le message d'erreur est retiré).
  Future<void> retry(LouMessage error) async {
    if (!error.isError || _loading) return;
    _messages.remove(error);
    await _ask(error.retryText ?? '');
  }

  Future<void> _ask(String text) async {
    _loading = true;
    notifyListeners();
    try {
      final reply = await backend.chat(_messages, page: LouBridge.currentPage);
      _addLou(reply);
    } on LouException catch (e) {
      _handleError(e, text);
    } catch (e) {
      debugPrint('[Lou] erreur inattendue : $e');
      _handleError(const LouException(LouErrorKind.server, 'Une erreur est survenue.'), text);
    } finally {
      _loading = false;
      _touch();
      notifyListeners();
    }
  }

  void _handleError(LouException e, String text) {
    // Serveur ou IA injoignable : le mode simplifié prend le relais.
    if (e.kind == LouErrorKind.offline || e.kind == LouErrorKind.aiUnavailable) {
      final local = engine.answer(text, user, categories);
      if (local != null) {
        _addLou(local);
        return;
      }
    }
    if (e.kind == LouErrorKind.sessionExpired) {
      _messages.add(LouMessage(
        id: _id(),
        author: LouAuthor.lou,
        text: e.message,
        isError: true,
        retryText: text,
        action: const LouAction(type: 'open_page', params: {'page': 'connexion'}, label: 'Me reconnecter'),
      ));
      return;
    }
    _messages.add(LouMessage(
      id: _id(),
      author: LouAuthor.lou,
      text: e.kind == LouErrorKind.offline || e.kind == LouErrorKind.aiUnavailable
          ? "${e.message} Je n'ai pas pu comprendre votre demande sans connexion."
          : e.message,
      isError: true,
      retryText: e.kind == LouErrorKind.badRequest ? null : text,
    ));
  }

  void _addLou(LouReply r) {
    _messages.add(LouMessage(
      id: _id(),
      author: LouAuthor.lou,
      text: r.text,
      action: r.action,
      suggestions: r.suggestions,
      degraded: r.degraded,
    ));
    while (_messages.length > maxMessages) {
      _messages.removeAt(0);
    }
    notifyListeners();
  }

  // ─── Actions ────────────────────────────────────────────────────────────────

  /// Exécute l'action d'un message. [confirm] est appelé pour les actions
  /// sensibles ; sans accord explicite, rien n'est fait.
  Future<LouExecResult?> runAction(
    LouMessage msg,
    Future<bool> Function(LouAction) confirm, {
    void Function(LouAction)? beforeExecute,
  }) async {
    final a = msg.action;
    if (a == null || msg.actionState == LouActionState.running || msg.actionState == LouActionState.done) {
      return null;
    }
    if (LouActionExecutor.needsAuth(a, user)) {
      _addLou(const LouReply(
        text: 'Pour cela, il faut être connecté. Vous avez déjà un compte ?',
        suggestions: ['Créer un compte'],
        action: LouAction(type: 'open_page', params: {'page': 'connexion'}, label: 'Se connecter'),
      ));
      return LouExecResult.needsAuth;
    }
    if (a.mustConfirm && !await confirm(a)) {
      msg.actionState = LouActionState.cancelled;
      _addLou(const LouReply(text: "Très bien, je n'ai rien fait. Autre chose ?"));
      return null;
    }
    msg.actionState = LouActionState.running;
    notifyListeners();
    beforeExecute?.call(a);
    LouExecResult result;
    try {
      result = await executor.run(a, user);
    } on LouException catch (e) {
      result = LouExecResult(LouExecStatus.failed, e.message);
    } catch (e) {
      debugPrint('[Lou] action ${a.type} : $e');
      result = const LouExecResult(LouExecStatus.failed, "L'action n'a pas pu aboutir.");
    }
    msg.actionState =
        result.status == LouExecStatus.done ? LouActionState.done : LouActionState.failed;
    if (result.message != null) {
      _addLou(LouReply(text: result.message!));
    } else if (a.type == 'prepare_request' && result.status == LouExecStatus.done) {
      _addLou(const LouReply(
        text: 'Choisissez un professionnel puis touchez « Contacter » : '
            'votre message sera déjà écrit, il ne restera qu\'à l\'envoyer.',
      ));
    }
    _touch();
    notifyListeners();
    return result;
  }

  // ─── Contexte utilisateur ───────────────────────────────────────────────────

  void _listenAuth() {
    try {
      final auth = Supabase.instance.client.auth;
      _authSub = auth.onAuthStateChange.listen((s) {
        if (s.event == AuthChangeEvent.signedOut) {
          user = LouUserContext.visitor;
          reset(); // pas de fuite de conversation entre deux personnes
        } else if (s.session != null) {
          unawaited(refreshUser());
        }
      });
      if (auth.currentUser != null) unawaited(refreshUser());
      unawaited(loadCategories());
    } catch (e) {
      debugPrint('[Lou] Supabase indisponible : $e');
    }
  }

  Future<void> refreshUser() async {
    final db = Supabase.instance.client;
    final uid = db.auth.currentUser?.id;
    if (uid == null) {
      user = LouUserContext.visitor;
      return;
    }
    try {
      final p = await db
          .from('utilisateurs')
          .select('role, pays, a_complete_profil, prenom')
          .eq('id', uid)
          .maybeSingle();
      user = LouUserContext.fromProfile(uid, p);
    } catch (e) {
      user = LouUserContext.fromProfile(uid, null);
    }
    notifyListeners();
  }

  Future<void> loadCategories() async {
    try {
      final rows = await Supabase.instance.client
          .from('categories_services')
          .select('id, nom, slug')
          .eq('est_valide', true)
          .order('ordre_affichage')
          .limit(80);
      categories = rows.map(LouCategory.fromJson).whereType<LouCategory>().toList();
    } catch (e) {
      debugPrint('[Lou] catégories indisponibles : $e');
    }
  }

  void _touch() => _lastActivity = _clock();
  String _id() => 'm${++_seq}';

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }
}
