/// Action guidée proposée par Lou.
///
/// Les champs [requiresAuth] et [requiresConfirmation] viennent du serveur
/// (lou-chat), jamais du modèle IA ; le client les applique en plus.
class LouAction {
  final String type;
  final Map<String, dynamic> params;
  final String label;
  final bool requiresAuth;
  final bool requiresConfirmation;

  /// Signature serveur, requise par lou-action pour les modifications.
  final String? token;

  const LouAction({
    required this.type,
    required this.params,
    required this.label,
    this.requiresAuth = false,
    this.requiresConfirmation = false,
    this.token,
  });

  static const types = {
    'open_page',
    'search_service',
    'prepare_request',
    'start_signup',
    'prefill_profile',
    'update_profile',
  };

  /// Actions toujours soumises à confirmation, quoi qu'indique la réponse.
  static const _alwaysConfirm = {'prepare_request', 'update_profile'};

  /// Actions exécutées par le serveur (lou-action) et non localement.
  bool get isServerSide => type == 'update_profile';

  bool get mustConfirm => requiresConfirmation || _alwaysConfirm.contains(type);

  String? param(String key) {
    final v = params[key];
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  static LouAction? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final type = raw['type'];
    if (type is! String || !types.contains(type)) return null;
    final params = raw['params'];
    final label = raw['label'];
    return LouAction(
      type: type,
      params: params is Map ? Map<String, dynamic>.from(params) : const {},
      label: label is String && label.isNotEmpty ? label : 'Continuer',
      requiresAuth: raw['requires_auth'] == true,
      requiresConfirmation: raw['requires_confirmation'] == true,
      token: raw['token'] is String ? raw['token'] as String : null,
    );
  }

  /// Texte de confirmation affiché avant une action sensible.
  String get confirmationText {
    switch (type) {
      case 'prepare_request':
        return 'Voici le message préparé pour le professionnel :\n\n« $requestDraft »\n\n'
            'Choisissez ensuite un professionnel : le message sera déjà écrit dans '
            "la discussion, et rien ne sera envoyé sans votre accord. Continuer ?";
      case 'update_profile':
        final champs = params.entries
            .map((e) => '• ${_fieldName(e.key)} : ${_fieldValue(e.value)}')
            .join('\n');
        return 'Je vais modifier votre profil :\n$champs\n\nConfirmez-vous ?';
      default:
        return 'Confirmez-vous cette action ?';
    }
  }

  /// Message de demande rédigé à partir des seules informations données.
  String get requestDraft {
    final metier = param('categorie_nom') ?? 'un service';
    final desc = param('description');
    final commune = param('commune');
    final sb = StringBuffer('Bonjour, je vous contacte via OnGère pour : $metier');
    if (commune != null) sb.write(', à $commune');
    sb.write('.');
    if (desc != null) sb.write(' ${desc.endsWith('.') ? desc : '$desc.'}');
    if (params['urgent'] == true) sb.write(" C'est urgent.");
    sb.write(' Êtes-vous disponible ?');
    return sb.toString();
  }

  static String _fieldName(String k) => const {
        'ville': 'Ville',
        'commune': 'Commune',
        'quartier': 'Quartier',
        'metier_personnalise': 'Métier',
        'savoir_faire': 'Savoir-faire',
        'disponible': 'Disponibilité',
      }[k] ??
      k;

  static String _fieldValue(Object? v) {
    if (v is bool) return v ? 'disponible' : 'indisponible';
    return v?.toString() ?? '';
  }
}
