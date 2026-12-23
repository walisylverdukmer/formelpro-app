import 'lou_action.dart';

enum LouAuthor { user, lou }

/// État d'exécution d'une action attachée à un message.
enum LouActionState { idle, running, done, cancelled, failed }

/// Un message de la conversation. Vit uniquement en mémoire (session).
class LouMessage {
  final String id;
  final LouAuthor author;
  final String text;
  final DateTime at;
  final LouAction? action;
  final List<String> suggestions;

  /// Réponse produite par le mode simplifié (sans IA).
  final bool degraded;

  /// Message d'erreur : le texte est l'explication, [retryText] le message
  /// utilisateur à renvoyer si l'on réessaie.
  final bool isError;
  final String? retryText;

  LouActionState actionState;

  LouMessage({
    required this.id,
    required this.author,
    required this.text,
    DateTime? at,
    this.action,
    this.suggestions = const [],
    this.degraded = false,
    this.isError = false,
    this.retryText,
    this.actionState = LouActionState.idle,
  }) : at = at ?? DateTime.now();

  bool get isUser => author == LouAuthor.user;

  /// Format attendu par lou-chat.
  Map<String, String> toApi() => {'role': isUser ? 'user' : 'lou', 'text': text};
}
