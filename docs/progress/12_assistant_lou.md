# 12 — Assistant Lou (v2 : moteur interne)

Assistant conversationnel (texte, français) disponible sur toutes les pages, visiteurs compris.
**Fonctionne sans aucune IA externe** : pas de clé, pas d'abonnement, pas de crédit.

## Architecture

```
Bouton flottant → LouChatSheet → LouController (mémoire de session, anti-abus)
   → LouEngine (niveau 1, dans l'app, toujours utilisé)
        IntentEngine → ServiceMatcher (lexique + vraies catégories)
        ContextManager (contexte multi-tours) → Flows (inscription, profil, demande, navigation)
        PlatformSearch → Supabase (session ou anon : RLS) → ResponseBuilder
   → LouActionExecutor (navigation vers les écrans existants)
   → Edge Function lou-action : prepare (validation + signature) puis execute (confirmé)
   ↘ Edge Function lou-chat (niveau 2, FACULTATIF, désactivé par défaut)
```

| Élément | Fichier |
|---|---|
| Moteur interne | `lib/features/lou/engine/` |
| Lexique métiers / lieux / synonymes | `lib/features/lou/engine/lou_lexicon.dart` |
| Recherche OnGère (cache 2 min, repli quartier → ville → pays) | `lib/features/lou/engine/platform_search.dart` |
| Interface IA externe + interrupteur | `lib/features/lou/engine/external_ai_provider.dart` |
| Pont vers les écrans existants | `lib/features/lou/services/lou_bridge.dart` |
| Modifications confirmées | `supabase/functions/lou-action/` |
| IA externe (Gemini aujourd'hui, autres via `PROVIDERS`) | `supabase/functions/lou-chat/` |
| Limitation des appels serveur | `supabase/migrations/20261223000000_lou_rate_limit.sql` |

## Données réelles (audit déc. 2026)

`technicien_categories` est vide et `categorie_id` presque jamais rempli : le métier réel est dans
`metier_personnalise`. La recherche combine donc catégorie, table de liaison **et** intitulé du métier
(termes fixes du lexique, jamais le texte saisi). Les communes de test (« Commune 2 ») déclenchent le repli
honnête sur la ville puis le pays.

## Règles

- **Jamais inventé** : professionnels, notes, disponibilités, prix et catégories viennent de la base. Zéro résultat est dit tel quel.
- **Une question à la fois**, rien de déjà dit n'est redemandé ; précision demandée si le besoin est ambigu.
- **Données personnelles** : uniquement celles écrites par l'utilisateur pendant la session ; jamais de mot de passe.
- **Confirmation obligatoire** : préparation de demande et modification de profil. La modification est d'abord validée et signée par `lou-action` (mode `prepare`), la confirmation affiche ce que le serveur acceptera. Aucune suppression, publication ni paiement.
- **Visiteurs** : discussion, découverte des services, recherche, préparation de l'inscription. Le reste demande un compte.
- **Mémoire** : session uniquement. Effacée après 30 min d'inactivité, à la déconnexion ou sur « Nouvelle conversation ». Rien n'est stocké en base.
- **Anti-abus** : 20 messages/minute dans l'app ; limites par IP/utilisateur côté Edge Functions.

## IA externe (facultative)

Désactivée par défaut des deux côtés. Pour l'activer plus tard :

```bash
flutter build web --dart-define=LOU_EXTERNAL_AI=true ...      # côté app
supabase secrets set LOU_AI_PROVIDER=gemini GEMINI_API_KEY=... # côté serveur
```

Elle n'est consultée que pour un message que le moteur interne n'a pas compris ; si elle échoue,
la réponse interne est conservée.

## Tests

```bash
flutter test test/lou/
deno test --allow-env supabase/functions/_shared/
# Recherche réelle, lecture seule (clé anon) :
flutter test test/lou/live --dart-define=LOU_LIVE=true --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
```
