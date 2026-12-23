// lou-action — actions de Lou qui modifient des données, en deux temps :
//  1. mode "prepare" : le serveur valide la demande (session, profil complet,
//     rôle, champs autorisés) et renvoie les paramètres normalisés, signés
//     pour cet utilisateur (10 min). Rien n'est écrit.
//  2. mode "execute" (défaut) : action signée et non expirée, confirmation
//     explicite, paramètres revalidés.
// L'écriture se fait avec le jeton de l'utilisateur : la RLS s'applique.
// Aucune suppression, publication ni paiement n'est possible ici.
import {
  allowRequest,
  corsHeaders,
  errorResponse,
  json,
  rateLimitKey,
  resolveAuth,
  signAction,
  verifyAction,
} from "../_shared/lou.ts";
import { sanitizeProfileUpdate } from "../_shared/lou_actions.ts";

const EXECUTABLE = new Set(["update_profile"]);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return errorResponse("method_not_allowed", 405, "Méthode non autorisée.");

  try {
    const auth = await resolveAuth(req);
    if (auth.sessionExpired) {
      return errorResponse("session_expired", 401, "Votre session a expiré. Reconnectez-vous pour continuer.");
    }
    if (!auth.user) return errorResponse("auth_required", 401, "Connectez-vous pour effectuer cette action.");
    if (!(await allowRequest(`${await rateLimitKey(req, auth.user)}:action`, 20, 300))) {
      return errorResponse("rate_limited", 429, "Trop de tentatives. Patientez une minute.");
    }

    let body: Record<string, unknown>;
    try {
      body = await req.json();
    } catch {
      return errorResponse("bad_request", 400, "Requête illisible.");
    }

    const type = typeof body.type === "string" ? body.type : "";
    const params = (body.params && typeof body.params === "object" ? body.params : {}) as Record<string, unknown>;
    if (!EXECUTABLE.has(type)) return errorResponse("action_forbidden", 403, "Cette action n'est pas autorisée.");

    if (body.mode === "prepare") {
      if (!auth.user.profilComplet) {
        return errorResponse("action_forbidden", 403, "Terminez d'abord votre inscription.");
      }
      const clean = sanitizeProfileUpdate(params, auth.user, null);
      if (!clean) return errorResponse("invalid_params", 400, "Ces informations ne peuvent pas être modifiées ici.");
      return json({
        action: {
          type,
          params: clean,
          label: "Mettre à jour mon profil",
          requires_auth: true,
          requires_confirmation: true,
          token: await signAction(auth.user.id, type, clean),
        },
      });
    }
    if (body.confirmed !== true) {
      return errorResponse("confirmation_required", 400, "Une confirmation est nécessaire.");
    }

    const check = await verifyAction(String(body.token ?? ""), auth.user.id, type, params);
    if (check === "expired") return errorResponse("action_expired", 410, "Cette action a expiré. Redemandez à Lou.");
    if (check !== "ok") return errorResponse("action_forbidden", 403, "Cette action n'est pas autorisée.");

    if (!auth.user.profilComplet) {
      return errorResponse("action_forbidden", 403, "Terminez d'abord votre inscription.");
    }
    // Revalidation complète (le rôle a pu changer depuis la proposition).
    const update = sanitizeProfileUpdate(params, auth.user, null);
    if (!update || Object.keys(update).length !== Object.keys(params).length) {
      return errorResponse("invalid_params", 400, "Certaines informations ne peuvent pas être modifiées.");
    }

    const { error } = await auth.db.from("utilisateurs").update(update).eq("id", auth.user.id);
    if (error) {
      console.error("[lou-action] update:", error.message);
      return errorResponse("action_failed", 500, "La modification n'a pas pu être enregistrée.");
    }
    return json({ ok: true, message: "C'est fait, votre profil est à jour.", updated: Object.keys(update) });
  } catch (e) {
    console.error("[lou-action] erreur:", e instanceof Error ? e.message : e);
    return errorResponse("server_error", 500, "Une erreur est survenue. Réessayez.");
  }
});
