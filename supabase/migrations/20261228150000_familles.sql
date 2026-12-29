-- =====================================================================
-- Familles (demande de Mathieu, 28/12/2026) : chaque utilisateur et chaque réservation
-- est rattaché à une famille, qui donne sa couleur sur le planning.
--   * la famille d'un membre se choisit dans la page Membres (propriétaire) ;
--   * celle d'un occupant se coche dans la réservation (administrateurs) ou dans la page Membres ;
--   * changer la famille d'un membre met à jour les réservations à son nom.
-- =====================================================================

CREATE TYPE famille AS ENUM ('BRUNO_VERO', 'DENIS_EVELYNE', 'PIERRE_CATHERINE', 'AUTRE');

ALTER TABLE membres ADD COLUMN famille famille NOT NULL DEFAULT 'AUTRE';
ALTER TABLE reservations ADD COLUMN famille famille NOT NULL DEFAULT 'AUTRE';

CREATE OR REPLACE FUNCTION public.reporter_famille_membre()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
    UPDATE reservations SET famille = NEW.famille
    WHERE lower(btrim(occupant)) = lower(btrim(NEW.prenom || ' ' || NEW.nom)) AND famille <> NEW.famille;
    RETURN NULL;
END $$;

CREATE TRIGGER membres_reporter_famille
    AFTER UPDATE OF famille ON membres
    FOR EACH ROW WHEN (OLD.famille IS DISTINCT FROM NEW.famille)
    EXECUTE FUNCTION public.reporter_famille_membre();

REVOKE EXECUTE ON FUNCTION public.reporter_famille_membre() FROM PUBLIC, anon, authenticated;
