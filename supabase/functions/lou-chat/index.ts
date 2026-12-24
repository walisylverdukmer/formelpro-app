// lou-chat — IA externe FACULTATIVE de Lou (niveau 2).
// Lou fonctionne sans elle : le moteur interne tourne dans l'application.
// Désactivée par défaut : sans secret LOU_AI_PROVIDER (ex. "gemini"), la
// fonction répond 503 ai_disabled immédiatement, sans appel externe ni coût.
// Un nouveau fournisseur (Groq…) s'ajoute dans PROVIDERS.
// Sans état : la mémoire de session vit dans l'application et n'est jamais
// enregistrée ici. Rien n'est écrit en base hormis un compteur anonyme
// d'appels (limitation), sans contenu de message.
import {
  allowRequest,
  cleanText,
  corsHeaders,
  errorResponse,
  json,
  LouUser,
  rateLimitKey,
  resolveAuth,
  signAction,
} from "../_shared/lou.ts";
import { Categorie, validateAction } from "../_shared/lou_actions.ts";
import { buildSystemPrompt, RESPONSE_SCHEMA } from "./prompt.ts";
import type { SupabaseClient } from "jsr:@supabase/supabase-js@2";

const GEMINI_KEY = Deno.env.get("GEMINI_API_KEY") ?? "";
const GEMINI_MODEL = Deno.env.get("GEMINI_MODEL") ?? "gemini-2.5-flash";
const MAX_HISTORY = 12;
const MAX_MESSAGE = 800;
const GEMINI_TIMEOUT_MS = 20_000;
const PROVIDER_NAME = (Deno.env.get("LOU_AI_PROVIDER") ?? "none").trim().toLowerCase();

interface InMessage {
  role: "user" | "lou";
  text: string;
}

// ─── Catalogue des métiers (cache court par instance) ─────────────────────────
let catCache: { at: number; items: Categorie[] } | null = null;

async function loadCategories(db: SupabaseClient): Promise<Categorie[]> {
  if (catCache && Date.now() - catCache.at < 10 * 60 * 1000) return catCache.items;
  const { data, error } = await db
    .from("categories_services")
    .select("id, nom, slug, description, groupe_parent")
    .eq("est_valide", true)
    .order("ordre_affichage")
    .limit(80);
  if (error || !data) return catCache?.items ?? [];
  const items = data.map((c: Record<string, unknown>) => ({
    id: String(c.id),
    nom: String(c.nom ?? ""),
    slug: String(c.slug ?? ""),
    description: typeof c.description === "string" ? c.description : null,
    groupe: typeof c.groupe_parent === "string" ? c.groupe_parent : null,
  }));
  catCache = { at: Date.now(), items };
  return items;
}

function parseMessages(raw: unknown): InMessage[] | null {
  if (!Array.isArray(raw)) return null;
  const out: InMessage[] = [];
  for (const m of raw.slice(-MAX_HISTORY)) {
    const role = m?.role === "lou" ? "lou" : m?.role === "user" ? "user" : null;
    const text = cleanText(m?.text, MAX_MESSAGE);
    if (role && text) out.push({ role, text });
  }
  while (out.length && out[0].role === "lou") out.shift(); // l'échange commence par l'utilisateur
  if (!out.length || out[out.length - 1].role !== "user") return null;
  return out;
}

// ─── Appel Gemini ─────────────────────────────────────────────────────────────
async function callGemini(system: string, messages: InMessage[]): Promise<Record<string, unknown>> {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), GEMINI_TIMEOUT_MS);
  try {
    const res = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${GEMINI_MODEL}:generateContent`,
      {
        method: "POST",
        signal: ctrl.signal,
        headers: { "Content-Type": "application/json", "x-goog-api-key": GEMINI_KEY },
        body: JSON.stringify({
          systemInstruction: { parts: [{ text: system }] },
          contents: messages.map((m) => ({ role: m.role === "lou" ? "model" : "user", parts: [{ text: m.text }] })),
          generationConfig: {
            temperature: 0.4,
            maxOutputTokens: 2048,
            responseMimeType: "application/json",
            responseSchema: RESPONSE_SCHEMA,
          },
          safetySettings: [
            { category: "HARM_CATEGORY_HARASSMENT", threshold: "BLOCK_MEDIUM_AND_ABOVE" },
            { category: "HARM_CATEGORY_HATE_SPEECH", threshold: "BLOCK_MEDIUM_AND_ABOVE" },
            { category: "HARM_CATEGORY_SEXUALLY_EXPLICIT", threshold: "BLOCK_MEDIUM_AND_ABOVE" },
            { category: "HARM_CATEGORY_DANGEROUS_CONTENT", threshold: "BLOCK_MEDIUM_AND_ABOVE" },
          ],
        }),
      },
    );
    if (!res.ok) throw new Error(`Gemini HTTP ${res.status}: ${(await res.text()).slice(0, 300)}`);
    const body = await res.json();
    const text = body?.candidates?.[0]?.content?.parts?.map((p: { text?: string }) => p.text ?? "").join("") ?? "";
    if (!text) throw new Error(`Gemini réponse vide (${body?.candidates?.[0]?.finishReason ?? "?"})`);
    return JSON.parse(text);
  } finally {
    clearTimeout(timer);
  }
}

function sanitizeSuggestions(raw: unknown): string[] {
  if (!Array.isArray(raw)) return [];
  return raw
    .map((s) => cleanText(s, 48))
    .filter((s): s is string => !!s)
    .slice(0, 4);
}

async function finalizeAction(
  raw: unknown,
  user: LouUser | null,
  categories: Categorie[],
  userText: string,
) {
  const action = validateAction(raw, user, categories, userText);
  if (action && action.requires_confirmation && user && action.type === "update_profile") {
    action.token = await signAction(user.id, action.type, action.params);
  }
  return action;
}

/** Fournisseur d'IA externe interchangeable. */
interface AiProvider {
  available(): boolean;
  complete(system: string, messages: InMessage[]): Promise<Record<string, unknown>>;
}

const PROVIDERS: Record<string, AiProvider> = {
  gemini: { available: () => GEMINI_KEY !== "", complete: callGemini },
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return errorResponse("method_not_allowed", 405, "Méthode non autorisée.");

  const provider = PROVIDERS[PROVIDER_NAME];
  if (!provider || !provider.available()) {
    return errorResponse("ai_disabled", 503, "L'assistant externe n'est pas activé.");
  }

  try {
    const auth = await resolveAuth(req);
    if (auth.sessionExpired) {
      return errorResponse("session_expired", 401, "Votre session a expiré. Reconnectez-vous pour continuer.");
    }

    const key = await rateLimitKey(req, auth.user);
    const limit = auth.user ? 40 : 20;
    if (!(await allowRequest(key, limit, 300))) {
      return errorResponse("rate_limited", 429, "Vous envoyez beaucoup de messages. Patientez une minute.");
    }

    let body: Record<string, unknown>;
    try {
      body = await req.json();
    } catch {
      return errorResponse("bad_request", 400, "Message illisible.");
    }
    const messages = parseMessages(body?.messages);
    if (!messages) return errorResponse("bad_request", 400, "Message vide ou trop long.");
    const page = cleanText((body?.context as Record<string, unknown> | undefined)?.page, 60) ?? "";

    const categories = await loadCategories(auth.db);
    const userText = messages.filter((m) => m.role === "user").map((m) => m.text).join("\n");

    let out: Record<string, unknown>;
    try {
      out = await provider.complete(buildSystemPrompt(auth.user, categories, page), messages);
    } catch (e) {
      console.error(`[lou-chat] ${PROVIDER_NAME}:`, e instanceof Error ? e.message : e);
      return errorResponse("ai_unavailable", 503, "Lou est momentanément indisponible.");
    }

    const action = await finalizeAction(out.action, auth.user, categories, userText);
    // Action proposée mais refusée par le serveur : la réponse de l'IA
    // (« c'est fait »…) serait trompeuse, on la remplace.
    const rejected = out.action != null && action === null;
    const rawType = (out.action as { type?: unknown } | null)?.type;
    const needsAccount = !auth.user && ["prepare_request", "prefill_profile", "update_profile"].includes(String(rawType));
    const reply = rejected
      ? (needsAccount
        ? "Pour cela, il faut d'abord un compte. Voulez-vous vous connecter ou créer un compte ?"
        : "Je ne peux pas faire cela directement, mais je peux vous guider. Que souhaitez-vous faire ?")
      : cleanText(out.reply, 1200) ?? "Pouvez-vous reformuler votre demande ?";

    return json({
      reply,
      intent: cleanText(out.intent, 40) ?? "autre",
      suggestions: sanitizeSuggestions(out.suggestions),
      action,
      connected: auth.user !== null,
    });
  } catch (e) {
    console.error("[lou-chat] erreur:", e instanceof Error ? e.message : e);
    return errorResponse("server_error", 500, "Une erreur est survenue. Réessayez.");
  }
});
