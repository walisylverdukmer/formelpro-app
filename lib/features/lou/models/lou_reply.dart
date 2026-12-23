import 'lou_action.dart';
import 'lou_pro.dart';

/// Réponse de Lou (moteur interne, ou IA externe facultative).
class LouReply {
  final String text;
  final List<String> suggestions;
  final LouAction? action;

  /// Professionnels réels trouvés en base, affichés sous la réponse.
  final List<LouPro> pros;

  /// Faux quand le moteur interne n'a pas compris (l'IA externe, si elle
  /// est activée, peut alors prendre le relais).
  final bool understood;

  /// Réponse produite par l'IA externe facultative.
  final bool fromExternalAi;

  const LouReply({
    required this.text,
    this.suggestions = const [],
    this.action,
    this.pros = const [],
    this.understood = true,
    this.fromExternalAi = false,
  });

  static LouReply fromJson(Map<String, dynamic> json) {
    final rawSugg = json['suggestions'];
    final reply = json['reply'];
    return LouReply(
      text: reply is String && reply.trim().isNotEmpty
          ? reply.trim()
          : 'Pouvez-vous reformuler votre demande ?',
      suggestions: rawSugg is List
          ? rawSugg.whereType<String>().where((s) => s.trim().isNotEmpty).take(4).toList()
          : const [],
      action: LouAction.fromJson(json['action']),
      fromExternalAi: true,
    );
  }
}

/// Erreur de dialogue avec le serveur, traduite en message simple.
class LouException implements Exception {
  final LouErrorKind kind;
  final String message;
  const LouException(this.kind, this.message);

  @override
  String toString() => 'LouException($kind): $message';
}

enum LouErrorKind {
  offline,
  aiUnavailable,
  sessionExpired,
  rateLimited,
  badRequest,
  forbidden,
  expired,
  server,
}
