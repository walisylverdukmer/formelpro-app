import 'lou_action.dart';

/// Réponse de Lou (serveur ou mode simplifié).
class LouReply {
  final String text;
  final List<String> suggestions;
  final LouAction? action;
  final bool degraded;

  const LouReply({
    required this.text,
    this.suggestions = const [],
    this.action,
    this.degraded = false,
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
