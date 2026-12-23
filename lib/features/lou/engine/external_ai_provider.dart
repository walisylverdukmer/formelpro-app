import '../models/lou_message.dart';
import '../models/lou_reply.dart';

/// Configuration de Lou.
class LouConfig {
  LouConfig._();

  /// IA externe facultative (niveau 2). DÉSACTIVÉE par défaut : aucun appel,
  /// aucune clé, aucun frais. Activation explicite au build :
  ///   --dart-define=LOU_EXTERNAL_AI=true
  /// (et côté serveur : secret LOU_AI_PROVIDER=gemini sur lou-chat).
  static const bool externalAiEnabled = bool.fromEnvironment('LOU_EXTERNAL_AI', defaultValue: false);
}

/// Fournisseur d'IA externe (Gemini, Groq…) branché derrière lou-chat.
/// N'est consulté que si le moteur interne n'a pas compris un message, et
/// jamais pour une fonctionnalité essentielle. Une panne est sans effet :
/// la réponse du moteur interne est conservée.
abstract class LouExternalAi {
  Future<LouReply> complete(List<LouMessage> history, {required String page});
}
