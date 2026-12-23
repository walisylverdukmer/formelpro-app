// Tests de la validation serveur de Lou.
// Lancer : deno test --allow-env supabase/functions/_shared/
import { assert, assertEquals } from "jsr:@std/assert@1";
import { Categorie, sanitizeProfileUpdate, validateAction } from "./lou_actions.ts";
import { cleanText, LouUser, saidByUser, signAction, verifyAction } from "./lou.ts";

Deno.env.set("LOU_ACTION_SECRET", "secret-de-test");

const cats: Categorie[] = [
  { id: "c-plomb", nom: "Plomberie", slug: "plomberie", description: null, groupe: null },
  { id: "c-gaz", nom: "Livraison de Gaz", slug: "gaz", description: null, groupe: null },
];
const client: LouUser = { id: "u1", role: "client", pays: "CIV", profilComplet: true, isAdmin: false, ville: null };
const tech: LouUser = { ...client, id: "u2", role: "technicien" };
const nouveau: LouUser = { ...client, id: "u3", profilComplet: false };

Deno.test("refuse les types d'action inconnus (suppression, paiement…)", () => {
  for (const type of ["delete_account", "pay", "publish", "sql", ""]) {
    assertEquals(validateAction({ type, params: {} }, client, cats, ""), null);
  }
  assertEquals(validateAction("open_page", client, cats, ""), null);
  assertEquals(validateAction(null, client, cats, ""), null);
});

Deno.test("open_page : pages connues seulement, droits revérifiés", () => {
  assertEquals(validateAction({ type: "open_page", params: { page: "admin" } }, client, cats, ""), null);
  const msg = validateAction({ type: "open_page", params: { page: "messages" } }, null, cats, "")!;
  assertEquals(msg.requires_auth, true); // le visiteur devra se connecter
  // Page visiteur interdite à un connecté, page technicien interdite à un client
  assertEquals(validateAction({ type: "open_page", params: { page: "inscription" } }, client, cats, ""), null);
  assertEquals(validateAction({ type: "open_page", params: { page: "verification_documents" } }, client, cats, ""), null);
  assert(validateAction({ type: "open_page", params: { page: "verification_documents" } }, tech, cats, ""));
});

Deno.test("search_service : seulement des métiers réels de la base", () => {
  assertEquals(validateAction({ type: "search_service", params: { categorie_id: "inventé" } }, null, cats, ""), null);
  const a = validateAction({ type: "search_service", params: { categorie_id: "c-plomb", commune: "Cocody" } }, null, cats, "")!;
  assertEquals(a.params, { categorie_id: "c-plomb", categorie_nom: "Plomberie", commune: "Cocody" });
  assertEquals(a.requires_auth, false);
});

Deno.test("prepare_request : client uniquement, confirmation forcée, champs filtrés", () => {
  assertEquals(validateAction({ type: "prepare_request", params: { categorie_id: "c-plomb" } }, tech, cats, ""), null);
  const a = validateAction({
    type: "prepare_request",
    params: { categorie_id: "c-plomb", description: "<b>fuite</b> sous l'évier", urgent: true, budget: 5000, sql: "drop" },
  }, client, cats, "")!;
  assertEquals(a.requires_confirmation, true);
  assertEquals(a.params, { categorie_id: "c-plomb", categorie_nom: "Plomberie", description: "fuite sous l'évier", urgent: true });
});

Deno.test("start_signup : visiteur seulement, e-mail jamais inventé", () => {
  assertEquals(validateAction({ type: "start_signup", params: { role: "client" } }, client, cats, ""), null);
  const said = "je m'appelle Awa, mon mail est Awa.K@mail.com";
  const ok = validateAction({ type: "start_signup", params: { role: "technicien", pays: "CMR", email: "awa.k@mail.com" } }, null, cats, said)!;
  assertEquals(ok.params, { role: "technicien", pays: "CMR", email: "awa.k@mail.com" });
  const invente = validateAction({ type: "start_signup", params: { role: "client", email: "awa@gmail.com", pays: "FR" } }, null, cats, said)!;
  assertEquals(invente.params, { role: "client" });
});

Deno.test("prefill_profile : seulement ce que l'utilisateur a écrit", () => {
  const said = "Je m'appelle Koné, j'habite à Yopougon";
  const a = validateAction({
    type: "prefill_profile",
    params: { prenom: "Awa", nom_complet: "Koné", commune: "Yopougon", savoir_faire: "plomberie" },
  }, nouveau, cats, said)!;
  assertEquals(a.params, { nom_complet: "Koné", commune: "Yopougon" });
  // Profil déjà complet → pas de préremplissage
  assertEquals(validateAction({ type: "prefill_profile", params: { commune: "Yopougon" } }, client, cats, said), null);
});

Deno.test("update_profile : champs autorisés selon le rôle, confirmation", () => {
  const said = "je suis maintenant à Cocody, quartier Angré, je suis soudeur";
  const c = validateAction({
    type: "update_profile",
    params: { commune: "Cocody", quartier: "Angré", metier_personnalise: "soudeur", is_admin: true, role: "technicien" },
  }, client, cats, said)!;
  assertEquals(c.params, { commune: "Cocody", quartier: "Angré" });
  assertEquals(c.requires_confirmation, true);
  const t = sanitizeProfileUpdate({ metier_personnalise: "soudeur", disponible: false }, tech, said)!;
  assertEquals(t, { metier_personnalise: "soudeur", disponible: false });
  assertEquals(validateAction({ type: "update_profile", params: { commune: "Cocody" } }, null, cats, said), null);
});

Deno.test("signature des actions : valide, falsifiée, autre utilisateur, expirée", async () => {
  const params = { commune: "Cocody" };
  const token = await signAction("u1", "update_profile", params);
  assertEquals(await verifyAction(token, "u1", "update_profile", params), "ok");
  assertEquals(await verifyAction(token, "u1", "update_profile", { commune: "Plateau" }), "invalid");
  assertEquals(await verifyAction(token, "u2", "update_profile", params), "invalid");
  assertEquals(await verifyAction("garbage", "u1", "update_profile", params), "invalid");
  const [, sig] = token.split(".");
  assertEquals(await verifyAction(`${Date.now() - 1000}.${sig}`, "u1", "update_profile", params), "expired");
});

Deno.test("nettoyage du texte", () => {
  assertEquals(cleanText("  <script>x</script> bonjour\u0000 ", 50), "x bonjour");
  assertEquals(cleanText(42, 10), null);
  assert(saidByUser("Cocody", "J'habite à COCODY"));
  assert(!saidByUser("Plateau", "J'habite à Cocody"));
});
