-- Lou — limitation des appels (non destructif, idempotent).
-- Ne stocke AUCUN contenu de conversation : uniquement une clé opaque
-- (identifiant utilisateur ou empreinte SHA-256 tronquée de l'IP), un compteur
-- et le début de la fenêtre. Les lignes expirées sont purgées à chaque appel.

CREATE TABLE IF NOT EXISTS public.lou_rate_limits (
  cle           text PRIMARY KEY,
  debut_fenetre timestamptz NOT NULL DEFAULT now(),
  compteur      integer     NOT NULL DEFAULT 0
);

ALTER TABLE public.lou_rate_limits ENABLE ROW LEVEL SECURITY;
-- Aucune policy : table inaccessible directement (anon/authenticated).
-- Seule la fonction SECURITY DEFINER ci-dessous y écrit.

CREATE OR REPLACE FUNCTION public.lou_rate_limit_hit(
  p_key text,
  p_limit integer,
  p_window_seconds integer
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_count integer;
BEGIN
  IF p_key IS NULL OR length(p_key) > 80 OR p_limit < 1 OR p_limit > 200
     OR p_window_seconds < 10 OR p_window_seconds > 3600 THEN
    RETURN false;
  END IF;

  DELETE FROM public.lou_rate_limits
   WHERE debut_fenetre < now() - interval '1 hour';

  INSERT INTO public.lou_rate_limits AS r (cle, debut_fenetre, compteur)
  VALUES (p_key, now(), 1)
  ON CONFLICT (cle) DO UPDATE
    SET compteur = CASE
          WHEN r.debut_fenetre < now() - make_interval(secs => p_window_seconds) THEN 1
          ELSE r.compteur + 1 END,
        debut_fenetre = CASE
          WHEN r.debut_fenetre < now() - make_interval(secs => p_window_seconds) THEN now()
          ELSE r.debut_fenetre END
  RETURNING compteur INTO v_count;

  RETURN v_count <= p_limit;
END;
$$;

REVOKE ALL ON FUNCTION public.lou_rate_limit_hit(text, integer, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.lou_rate_limit_hit(text, integer, integer) TO service_role;

-- Supabase accorde par défaut EXECUTE/ALL aux rôles anon et authenticated :
-- on les retire explicitement (seule l'Edge Function, en service_role, y accède).
REVOKE EXECUTE ON FUNCTION public.lou_rate_limit_hit(text, integer, integer) FROM anon, authenticated;
REVOKE ALL ON TABLE public.lou_rate_limits FROM anon, authenticated;
