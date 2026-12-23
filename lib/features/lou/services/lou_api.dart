import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/lou_action.dart';
import '../models/lou_message.dart';
import '../models/lou_reply.dart';

/// Accès au serveur de Lou. Abstrait pour pouvoir être simulé en test.
/// - [chat] : IA externe facultative (lou-chat), désactivée par défaut.
/// - [prepare] / [execute] : modifications confirmées (lou-action), qui
///   restent l'autorité serveur (session, droits, champs autorisés, RLS).
abstract class LouBackend {
  Future<LouReply> chat(List<LouMessage> history, {required String page});

  /// Fait valider l'action par le serveur, qui renvoie les paramètres
  /// normalisés et une signature à usage unique (10 min).
  Future<LouAction> prepare(LouAction action);

  Future<String> execute(LouAction action);
}

/// Implémentation Supabase : Edge Functions lou-chat et lou-action.
/// Le client envoie le jeton de session courant (ou la clé anon pour un
/// visiteur) ; la clé Gemini n'existe que côté serveur.
class SupabaseLouBackend implements LouBackend {
  static const _timeout = Duration(seconds: 30);
  static const maxHistory = 12;

  SupabaseLouBackend([this._client]);

  final SupabaseClient? _client;
  SupabaseClient get _db => _client ?? Supabase.instance.client;

  @override
  Future<LouReply> chat(List<LouMessage> history, {required String page}) async {
    final messages = history
        .where((m) => !m.isError)
        .map((m) => m.toApi())
        .toList();
    final recent = messages.length > maxHistory
        ? messages.sublist(messages.length - maxHistory)
        : messages;
    final data = await _invoke('lou-chat', {
      'messages': recent,
      'context': {'page': page},
    });
    return LouReply.fromJson(data);
  }

  @override
  Future<LouAction> prepare(LouAction action) async {
    final data = await _invoke('lou-action', {
      'mode': 'prepare',
      'type': action.type,
      'params': action.params,
    });
    final validated = LouAction.fromJson(data['action']);
    if (validated == null || validated.token == null) {
      throw const LouException(LouErrorKind.forbidden, "Cette modification n'est pas possible.");
    }
    return validated;
  }

  @override
  Future<String> execute(LouAction action) async {
    final data = await _invoke('lou-action', {
      'mode': 'execute',
      'type': action.type,
      'params': action.params,
      'token': action.token,
      'confirmed': true,
    });
    final msg = data['message'];
    return msg is String && msg.isNotEmpty ? msg : "C'est fait.";
  }

  Future<Map<String, dynamic>> _invoke(String fn, Map<String, dynamic> body) async {
    try {
      final res = await _db.functions.invoke(fn, body: body).timeout(_timeout);
      final data = res.data;
      if (data is Map) return Map<String, dynamic>.from(data);
      throw const LouException(LouErrorKind.server, 'Réponse inattendue du serveur.');
    } on FunctionException catch (e) {
      throw mapFunctionError(e.status, e.details);
    } on TimeoutException {
      throw const LouException(LouErrorKind.offline, 'La connexion est trop lente. Réessayez.');
    } on LouException {
      rethrow;
    } catch (e) {
      debugPrint('[Lou] $fn indisponible : $e');
      throw const LouException(LouErrorKind.offline, 'Connexion impossible. Vérifiez votre réseau.');
    }
  }

  /// Traduit une erreur HTTP de fonction en message simple.
  @visibleForTesting
  static LouException mapFunctionError(int status, Object? details) {
    String? serverMsg;
    String? code;
    if (details is Map) {
      final m = details['message'];
      final c = details['error'];
      if (m is String) serverMsg = m;
      if (c is String) code = c;
    }
    switch (status) {
      case 401:
        if (code == 'auth_required') {
          return LouException(LouErrorKind.forbidden, serverMsg ?? 'Connectez-vous pour continuer.');
        }
        return const LouException(LouErrorKind.sessionExpired,
            'Votre session a expiré. Reconnectez-vous pour continuer.');
      case 403:
        return LouException(LouErrorKind.forbidden, serverMsg ?? "Cette action n'est pas autorisée.");
      case 404:
        return const LouException(LouErrorKind.aiUnavailable, 'Lou est momentanément indisponible.');
      case 410:
        return LouException(LouErrorKind.expired, serverMsg ?? 'Cette action a expiré.');
      case 429:
        return LouException(LouErrorKind.rateLimited,
            serverMsg ?? 'Vous envoyez beaucoup de messages. Patientez une minute.');
      case 400:
        return LouException(LouErrorKind.badRequest, serverMsg ?? 'Message non compris. Reformulez.');
      case 502:
      case 503:
      case 504:
        return const LouException(LouErrorKind.aiUnavailable, 'Lou est momentanément indisponible.');
      default:
        return LouException(LouErrorKind.server, serverMsg ?? 'Une erreur est survenue. Réessayez.');
    }
  }
}
