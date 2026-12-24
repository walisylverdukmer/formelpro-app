import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../engine/external_ai_provider.dart';
import '../engine/lou_engine.dart';
import '../models/lou_action.dart';
import '../models/lou_context.dart';
import '../models/lou_message.dart';
import '../models/lou_pro.dart';
import '../models/lou_reply.dart';
import 'lou_action_executor.dart';
import 'lou_api.dart';
import 'lou_bridge.dart';

/// Session de conversation avec Lou.
///
/// Niveau 1 — moteur interne ([LouEngine]) : toujours utilisé, sans IA externe.
/// Niveau 2 — IA externe facultative : consultée seulement si elle est activée
/// ET que le moteur interne n'a pas compris ; sa panne est sans effet.
///
/// Mémoire de session uniquement : rien n'est écrit sur l'appareil ni en base.
/// Effacée après [idleTimeout] d'inactivité, à la déconnexion, à la fermeture
/// de l'application ou sur « Nouvelle conversation ».
class LouController extends ChangeNotifier {
  LouController({
    LouBackend? backend,
    LouEngine? engine,
    DateTime Function()? clock,
    bool listenAuth = true,
    bool? externalAi,
  })  : backend = backend ?? SupabaseLouBackend(),
        engine = engine ?? LouEngine(),
        externalAi = externalAi ?? LouConfig.externalAiEnabled,
        _clock = clock ?? DateTime.now {
    if (listenAuth) _listenAuth();
  }

  static LouController? _instance;
  static LouController get instance => _instance ??= LouController();

  static const idleTimeout = Duration(minutes: 30);
  static const maxMessages = 40;

  /// Anti-abus : au plus [burstLimit] messages par minute.
  static const burstLimit = 20;

  final LouBackend backend;
  final LouEngine engine;
  final bool externalAi;
  final DateTime Function() _clock;
  late final LouActionExecutor executor = LouActionExecutor(backend);

  final List<LouMessage> _messages = [];
  List<LouMessage> get messages => List.unmodifiable(_messages);

  bool _loading = false;
  bool get loading => _loading;

  LouUserContext user = LouUserContext.visitor;
  List<LouCategory> get categories => engine.categories;
  set categories(List<LouCategory> c) => engine.categories = c;

  DateTime? _lastActivity;
  final List<DateTime> _recent = [];
  int _seq = 0;
  StreamSubscription<AuthState>? _authSub;

  // ─── Session ────────────────────────────────────────────────────────────────

  void open() {
    expireIfIdle();
    if (_messages.isEmpty) _addLou(engine.welcome(user));
  }

  void expireIfIdle() {
    final last = _lastActivity;
    if (last != null && _clock().difference(last) > idleTimeout) reset(notify: false);
  }

  void reset({bool notify = true}) {
    _messages.clear();
    _recent.clear();
    _lastActivity = null;
    _loading = false;
    engine.reset();
    LouBridge.clearSessionData();
    if (notify) notifyListeners();
  }

  // ─── Conversation ───────────────────────────────────────────────────────────

  Future<void> send(String raw) async {
    final text = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text.isEmpty || _loading) return;
    expireIfIdle();
    _messages.add(LouMessage(id: _id(), author: LouAuthor.user,
        text: text.length > 800 ? text.substring(0, 800) : text));
    _touch();
    if (_tooFast()) {
      _addLou(const LouReply(text: 'Vous allez un peu vite ! Patientez quelques secondes puis réessayez.'));
      return;
    }
    await _ask(text);
  }

  bool _tooFast() {
    final now = _clock();
    _recent.removeWhere((t) => now.difference(t) > const Duration(minutes: 1));
    _recent.add(now);
    return _recent.length > burstLimit;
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
      var reply = await engine.process(text, user);
      if (!reply.understood && externalAi) reply = await _externalOr(reply);
      _addLou(reply);
    } catch (e) {
      debugPrint('[Lou] erreur inattendue : $e');
      _messages.add(LouMessage(
        id: _id(),
        author: LouAuthor.lou,
        text: 'Une erreur est survenue. Réessayez.',
        isError: true,
        retryText: text,
      ));
    } finally {
      _loading = false;
      _touch();
      notifyListeners();
    }
  }

  /// IA externe facultative : en cas d'échec, on garde la réponse interne.
  Future<LouReply> _externalOr(LouReply internal) async {
    try {
      return await backend.chat(_messages, page: LouBridge.currentPage);
    } catch (e) {
      debugPrint('[Lou] IA externe indisponible, moteur interne conservé : $e');
      return internal;
    }
  }

  void _addLou(LouReply r) {
    _messages.add(LouMessage(
      id: _id(),
      author: LouAuthor.lou,
      text: r.text,
      action: r.action,
      suggestions: r.suggestions,
      pros: r.pros,
      fromExternalAi: r.fromExternalAi,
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
    var a = msg.action;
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
    msg.actionState = LouActionState.running;
    notifyListeners();
    try {
      // Les modifications sont d'abord validées par le serveur : la
      // confirmation porte sur ce que le serveur acceptera réellement.
      if (a.isServerSide && a.token == null) a = await backend.prepare(a);
    } on LouException catch (e) {
      return _fail(msg, e.message);
    } catch (e) {
      return _fail(msg, "L'action n'a pas pu être préparée.");
    }
    // Pas d'indicateur de chargement pendant que la personne décide.
    msg.actionState = LouActionState.idle;
    notifyListeners();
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
      result = await executor.run(a, user, pros: _prosFor(msg));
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

  LouExecResult _fail(LouMessage msg, String message) {
    msg.actionState = LouActionState.failed;
    _addLou(LouReply(text: message));
    return LouExecResult(LouExecStatus.failed, message);
  }

  /// Liste complète de la dernière recherche, pour « Voir les professionnels ».
  List<LouPro> _prosFor(LouMessage msg) =>
      engine.ctx.lastResults.isNotEmpty ? engine.ctx.lastResults : msg.pros;

  /// Ouvre la fiche existante d'un professionnel trouvé par Lou.
  void openPro(LouPro pro) => executor.openPro(pro, user);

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
      unawaited(engine.loadCategories());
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
          .select('role, pays, a_complete_profil, prenom, ville, commune')
          .eq('id', uid)
          .maybeSingle();
      user = LouUserContext.fromProfile(uid, p);
    } catch (e) {
      user = LouUserContext.fromProfile(uid, null);
    }
    notifyListeners();
  }

  void _touch() => _lastActivity = _clock();
  String _id() => 'm${++_seq}';

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }
}
