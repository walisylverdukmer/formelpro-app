// Catalogue des actions guidées de Lou et leur validation serveur.
// Le modèle peut proposer n'importe quoi : seules les actions listées ici, avec
// des paramètres conformes et compatibles avec l'utilisateur réel, sont gardées.
import { cleanText, LouUser, saidByUser } from "./lou.ts";

export interface Categorie {
  id: string;
  nom: string;
  slug: string;
  description: string | null;
  groupe: string | null;
}

export interface LouAction {
  type: string;
  params: Record<string, unknown>;
  label: string;
  requires_auth: boolean;
  requires_confirmation: boolean;
  token?: string;
}

type Role = "client" | "technicien";

interface PageDef {
  label: string;
  auth: boolean;
  roles?: Role[];
  visitorOnly?: boolean;
}

// Pages réellement présentes dans l'application (voir lou_action_executor.dart).
export const PAGES: Record<string, PageDef> = {
  accueil: { label: "Ouvrir l'accueil", auth: false },
  connexion: { label: "Se connecter", auth: false, visitorOnly: true },
  inscription: { label: "Créer mon compte", auth: false, visitorOnly: true },
  devenir_prestataire: { label: "M'inscrire comme professionnel", auth: false, visitorOnly: true },
  mot_de_passe: { label: "Réinitialiser mon mot de passe", auth: false },
  messages: { label: "Ouvrir mes messages", auth: true },
  demandes: { label: "Voir mes demandes", auth: true, roles: ["client"] },
  missions: { label: "Voir mes missions", auth: true, roles: ["technicien"] },
  profil: { label: "Ouvrir mon profil", auth: true },
  modifier_profil: { label: "Modifier mon profil", auth: true },
  notifications: { label: "Voir mes notifications", auth: true },
  preferences_notifications: { label: "Régler mes notifications", auth: true },
  paiements: { label: "Voir mes paiements", auth: true },
  verification_documents: { label: "Vérifier mes documents", auth: true, roles: ["technicien"] },
  completer_profil: { label: "Terminer mon inscription", auth: true },
};

export const PROFILE_TEXT_FIELDS = ["prenom", "nom_complet", "ville", "commune", "quartier", "savoir_faire"] as const;
const UPDATE_FIELDS_ALL = ["ville", "commune", "quartier"] as const;
const UPDATE_FIELDS_TECH = ["metier_personnalise", "savoir_faire"] as const;

const EMAIL_RE = /^[^\s@]{1,64}@[^\s@]{1,190}\.[a-z]{2,24}$/i;

function str(v: unknown, max: number): string | null {
  return cleanText(v, max);
}

// Mise à jour de profil autorisée pour cet utilisateur : utilisé par lou-chat
// (proposition) et par lou-action (exécution), avec les mêmes règles.
export function sanitizeProfileUpdate(
  raw: Record<string, unknown>,
  user: LouUser,
  userText: string | null,
): Record<string, unknown> | null {
  const out: Record<string, unknown> = {};
  const allowed: string[] = [...UPDATE_FIELDS_ALL];
  if (user.role === "technicien") allowed.push(...UPDATE_FIELDS_TECH);
  for (const f of allowed) {
    const v = str(raw[f], f === "savoir_faire" ? 300 : 80);
    if (!v) continue;
    if (userText !== null && !saidByUser(v, userText)) continue;
    out[f] = v;
  }
  if (user.role === "technicien" && typeof raw["disponible"] === "boolean") {
    out["disponible"] = raw["disponible"];
  }
  return Object.keys(out).length ? out : null;
}

function describeUpdate(p: Record<string, unknown>): string {
  const names: Record<string, string> = {
    ville: "ville",
    commune: "commune",
    quartier: "quartier",
    metier_personnalise: "métier",
    savoir_faire: "savoir-faire",
    disponible: "disponibilité",
  };
  return Object.keys(p).map((k) => names[k] ?? k).join(", ");
}

export function validateAction(
  raw: unknown,
  user: LouUser | null,
  categories: Categorie[],
  userText: string,
): LouAction | null {
  if (!raw || typeof raw !== "object") return null;
  const a = raw as { type?: unknown; params?: unknown };
  const type = typeof a.type === "string" ? a.type : "";
  const p = (a.params && typeof a.params === "object" ? a.params : {}) as Record<string, unknown>;
  const connected = user !== null;
  const cat = categories.find((c) => c.id === p["categorie_id"]);

  switch (type) {
    case "open_page": {
      const page = typeof p["page"] === "string" ? p["page"] : "";
      const def = PAGES[page];
      if (!def) return null;
      if (def.visitorOnly && connected) return null;
      if (def.roles && user && !def.roles.includes(user.role)) return null;
      if (page === "completer_profil" && (!user || user.profilComplet)) return null;
      return { type, params: { page }, label: def.label, requires_auth: def.auth, requires_confirmation: false };
    }

    case "search_service": {
      if (!cat) return null;
      const commune = str(p["commune"], 60);
      return {
        type,
        params: { categorie_id: cat.id, categorie_nom: cat.nom, ...(commune ? { commune } : {}) },
        label: `Voir les professionnels : ${cat.nom}`,
        requires_auth: false,
        requires_confirmation: false,
      };
    }

    case "prepare_request": {
      // Rédige le message de demande et ouvre la liste des professionnels du
      // métier : le message est prérempli (jamais envoyé) dans la discussion
      // avec le professionnel choisi. L'envoi reste un geste de l'utilisateur.
      if (!cat) return null;
      if (user && user.role !== "client") return null;
      const params: Record<string, unknown> = { categorie_id: cat.id, categorie_nom: cat.nom };
      const description = str(p["description"], 400);
      const commune = str(p["commune"], 60);
      if (description) params.description = description;
      if (commune) params.commune = commune;
      if (p["urgent"] === true) params.urgent = true;
      return {
        type,
        params,
        label: `Préparer ma demande : ${cat.nom}`,
        requires_auth: true,
        requires_confirmation: true,
      };
    }

    case "start_signup": {
      if (connected) return null;
      const role: Role = p["role"] === "technicien" ? "technicien" : "client";
      const params: Record<string, unknown> = { role };
      if (p["pays"] === "CIV" || p["pays"] === "CMR") params.pays = p["pays"];
      const email = str(p["email"], 254);
      if (email && EMAIL_RE.test(email) && saidByUser(email, userText)) params.email = email.toLowerCase();
      return {
        type,
        params,
        label: role === "technicien" ? "Créer mon compte professionnel" : "Créer mon compte",
        requires_auth: false,
        requires_confirmation: false,
      };
    }

    case "prefill_profile": {
      if (!user || user.profilComplet) return null;
      const params: Record<string, unknown> = {};
      for (const f of PROFILE_TEXT_FIELDS) {
        if (f === "savoir_faire" && user.role !== "technicien") continue;
        const v = str(p[f], f === "savoir_faire" ? 300 : 80);
        if (v && saidByUser(v, userText)) params[f] = v;
      }
      if (!Object.keys(params).length) return null;
      return {
        type,
        params,
        label: "Préremplir mon profil",
        requires_auth: true,
        requires_confirmation: false,
      };
    }

    case "update_profile": {
      if (!user || !user.profilComplet) return null;
      const params = sanitizeProfileUpdate(p, user, userText);
      if (!params) return null;
      return {
        type,
        params,
        label: `Mettre à jour : ${describeUpdate(params)}`,
        requires_auth: true,
        requires_confirmation: true,
      };
    }

    default:
      return null;
  }
}
