import 'lou_action.dart';
import 'lou_pro.dart';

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

  /// Professionnels réels trouvés en base.
  final List<LouPro> pros;

  /// Réponse produite par l'IA externe facultative (sinon : moteur interne).
  final bool fromExternalAi;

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
    this.pros = const [],
    this.fromExternalAi = false,
    this.isError = false,
    this.retryText,
    this.actionState = LouActionState.idle,
  }) : at = at ?? DateTime.now();

  bool get isUser => author == LouAuthor.user;

  /// Format attendu par l'IA externe (lou-chat).
  Map<String, String> toApi() => {'role': isUser ? 'user' : 'lou', 'text': text};
}
