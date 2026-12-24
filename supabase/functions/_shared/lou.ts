// Module partagé des Edge Functions de Lou (lou-chat, lou-action).
// Règle d'or : Gemini propose, le serveur décide. Toute action renvoyée au
// client passe par validateAction(), qui s'appuie sur l'état d'authentification
// vérifié ici, jamais sur ce que dit le modèle ou le client.
import { createClient, SupabaseClient } from "jsr:@supabase/supabase-js@2";

export const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
  });
}

export function errorResponse(code: string, status: number, message: string): Response {
  return json({ error: code, message }, status);
}

// ─── Authentification ─────────────────────────────────────────────────────────

export interface LouUser {
  id: string;
  role: "client" | "technicien";
  pays: "CIV" | "CMR";
  profilComplet: boolean;
  isAdmin: boolean;
  ville: string | null;
}

export interface LouAuth {
  db: SupabaseClient; // client à la portée de l'appelant : RLS appliquée
  user: LouUser | null; // null = visiteur
  sessionExpired: boolean; // jeton utilisateur présent mais invalide
}

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SUPABASE_ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? "";

function bearer(req: Request): string | null {
  const h = req.headers.get("Authorization") ?? "";
  const m = h.match(/^Bearer\s+(.+)$/i);
  return m ? m[1].trim() : null;
}

// Le jeton anon a role=anon ; un jeton utilisateur a role=authenticated.
function isUserJwt(token: string): boolean {
  try {
    const payload = JSON.parse(atob(token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/")));
    return payload?.role === "authenticated";
  } catch {
    return false;
  }
}

export async function resolveAuth(req: Request): Promise<LouAuth> {
  const token = bearer(req);
  const userToken = token && isUserJwt(token) ? token : null;
  const db = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
    global: { headers: userToken ? { Authorization: `Bearer ${userToken}` } : {} },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  if (!userToken) return { db, user: null, sessionExpired: false };

  const { data, error } = await db.auth.getUser(userToken);
  if (error || !data?.user) return { db, user: null, sessionExpired: true };

  const { data: p } = await db
    .from("utilisateurs")
    .select("role, pays, a_complete_profil, is_admin, ville")
    .eq("id", data.user.id)
    .maybeSingle();

  return {
    db,
    sessionExpired: false,
    user: {
      id: data.user.id,
      role: p?.role === "technicien" ? "technicien" : "client",
      pays: p?.pays === "CMR" ? "CMR" : "CIV",
      profilComplet: p?.a_complete_profil === true,
      isAdmin: p?.is_admin === true,
      ville: typeof p?.ville === "string" ? p.ville : null,
    },
  };
}

// ─── Limitation des appels ────────────────────────────────────────────────────
// Fenêtre glissante simple. Utilise la fonction SQL lou_rate_limit_hit si la
// migration est appliquée (compteur partagé entre instances), sinon un
// compteur en mémoire par instance (meilleur effort).

const memoryHits = new Map<string, number[]>();

async function sha256(text: string): Promise<string> {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

export async function rateLimitKey(req: Request, user: LouUser | null): Promise<string> {
  if (user) return `u:${user.id}`;
  const ip = (req.headers.get("x-forwarded-for") ?? "").split(",")[0].trim() || "inconnu";
  return `v:${(await sha256(ip)).slice(0, 32)}`; // l'IP n'est jamais stockée en clair
}

// Client service réservé au compteur : jamais utilisé pour lire ou écrire des
// données métier, et jamais exposé au modèle.
let serviceDb: SupabaseClient | null = null;
function rateLimitDb(): SupabaseClient | null {
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!key) return null;
  serviceDb ??= createClient(SUPABASE_URL, key, { auth: { persistSession: false, autoRefreshToken: false } });
  return serviceDb;
}

export async function allowRequest(key: string, limit: number, windowSeconds: number): Promise<boolean> {
  try {
    const db = rateLimitDb();
    if (!db) throw new Error("pas de clé service");
    const { data, error } = await db.rpc("lou_rate_limit_hit", {
      p_key: key,
      p_limit: limit,
      p_window_seconds: windowSeconds,
    });
    if (!error && typeof data === "boolean") return data;
  } catch (_) { /* migration absente : repli mémoire */ }

  const now = Date.now();
  const hits = (memoryHits.get(key) ?? []).filter((t) => now - t < windowSeconds * 1000);
  if (hits.length >= limit) {
    memoryHits.set(key, hits);
    return false;
  }
  hits.push(now);
  memoryHits.set(key, hits);
  return true;
}

// ─── Normalisation ────────────────────────────────────────────────────────────

export function normalize(s: string): string {
  return s
    .toLowerCase()
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[^a-z0-9@.+\- ]/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}

export function cleanText(v: unknown, max: number): string | null {
  if (typeof v !== "string") return null;
  // Retire les caractères de contrôle et les balises éventuelles.
  const s = v.replace(/[\u0000-\u001f\u007f]/g, " ").replace(/<[^>]*>/g, "").replace(/\s+/g, " ").trim();
  if (!s) return null;
  return s.slice(0, max);
}

// Une donnée personnelle n'est acceptée que si l'utilisateur l'a lui-même
// écrite pendant la session : Lou n'invente jamais d'information personnelle.
export function saidByUser(value: string, userText: string): boolean {
  const v = normalize(value);
  return v.length > 0 && normalize(userText).includes(v);
}

// ─── Signature des actions sensibles ──────────────────────────────────────────
// lou-chat signe chaque action confirmable ; lou-action refuse toute action
// non signée, expirée, ou signée pour un autre utilisateur.

const ACTION_TTL_MS = 10 * 60 * 1000;

async function hmacKey(): Promise<CryptoKey> {
  const secret = Deno.env.get("LOU_ACTION_SECRET") ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!secret) throw new Error("Secret de signature absent");
  const raw = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(`lou-action:${secret}`));
  return crypto.subtle.importKey("raw", raw, { name: "HMAC", hash: "SHA-256" }, false, ["sign", "verify"]);
}

function stable(obj: Record<string, unknown>): string {
  return JSON.stringify(Object.keys(obj).sort().reduce((a, k) => ({ ...a, [k]: obj[k] }), {}));
}

const b64 = (buf: ArrayBuffer) => btoa(String.fromCharCode(...new Uint8Array(buf)));

export async function signAction(userId: string, type: string, params: Record<string, unknown>): Promise<string> {
  const exp = Date.now() + ACTION_TTL_MS;
  const payload = `${userId}|${type}|${stable(params)}|${exp}`;
  const sig = await crypto.subtle.sign("HMAC", await hmacKey(), new TextEncoder().encode(payload));
  return `${exp}.${b64(sig)}`;
}

export async function verifyAction(
  token: string,
  userId: string,
  type: string,
  params: Record<string, unknown>,
): Promise<"ok" | "expired" | "invalid"> {
  const [expStr, sig] = (token ?? "").split(".");
  const exp = Number(expStr);
  if (!exp || !sig) return "invalid";
  if (Date.now() > exp) return "expired";
  const payload = `${userId}|${type}|${stable(params)}|${exp}`;
  try {
    const raw = Uint8Array.from(atob(sig), (c) => c.charCodeAt(0));
    const ok = await crypto.subtle.verify("HMAC", await hmacKey(), raw, new TextEncoder().encode(payload));
    return ok ? "ok" : "invalid";
  } catch {
    return "invalid";
  }
}
