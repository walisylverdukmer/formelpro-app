# 12 — Assistant Lou (v1)

Assistant conversationnel (texte, français) disponible sur toutes les pages, visiteurs compris.

## Architecture

```
Bouton flottant (MaterialApp.builder) → LouChatSheet → LouController (mémoire de session)
   → Edge Function lou-chat  → Gemini (clé côté serveur uniquement)
   → Edge Function lou-action → update utilisateurs (JWT utilisateur + RLS)
   ↘ LouLocalEngine (mode simplifié si serveur/Gemini indisponible)
```

| Élément | Fichier |
|---|---|
| Module Flutter | `lib/features/lou/` (models, services, screens, widgets) |
| Pont vers les écrans existants | `lib/features/lou/services/lou_bridge.dart` |
| Conversation + Gemini | `supabase/functions/lou-chat/` |
| Exécution des modifications confirmées | `supabase/functions/lou-action/` |
| Validation des actions (catalogue, droits) | `supabase/functions/_shared/lou_actions.ts` |
| Limitation des appels (optionnelle) | `supabase/migrations/20261223000000_lou_rate_limit.sql` |

## Règles

- **Gemini propose, le serveur décide** : toute action passe par `validateAction()` (type connu, métier réel, page existante, rôle et session vérifiés).
- **Données personnelles** : une valeur (nom, e-mail, commune…) n'est acceptée que si l'utilisateur l'a écrite pendant la session.
- **Confirmation obligatoire** : préparation de demande et modification de profil. Aucune suppression, publication ni paiement via Lou.
- **Préparer une demande** : Lou rédige le message, ouvre les professionnels du métier ; le message est prérempli (jamais envoyé) dans le chat avec le professionnel choisi.
- **Mémoire** : session uniquement, en mémoire de l'app. Effacée après 30 min d'inactivité, à la déconnexion ou sur « Nouvelle conversation ». Rien n'est stocké en base (le compteur de limitation ne contient aucun message).

## Mise en service

```bash
supabase link --project-ref elsweibfytmvaeasekaf
supabase secrets set GEMINI_API_KEY=<clé Google AI Studio>
supabase secrets set GEMINI_MODEL=gemini-2.5-flash        # optionnel
supabase secrets set LOU_ACTION_SECRET=<chaîne aléatoire>  # optionnel (sinon dérivé de la clé service)
supabase functions deploy lou-chat
supabase functions deploy lou-action
supabase db push   # ou exécuter la migration lou_rate_limit dans l'éditeur SQL (non destructive)
```

## Tests

```bash
flutter test test/lou/
deno test --allow-env supabase/functions/_shared/
```
