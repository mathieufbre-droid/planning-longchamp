-- Scénarios de vérification des règles (à lancer après stubs + migrations)
\set ON_ERROR_STOP on
GRANT USAGE ON SCHEMA public TO authenticated;

INSERT INTO auth.users VALUES
 ('00000000-0000-0000-0000-00000000000a','admin@x.fr','{"nom":"Martin","prenom":"Anne"}'),
 ('00000000-0000-0000-0000-00000000000b','lecteur@x.fr','{"nom":"Martin","prenom":"Paul"}'),
 ('00000000-0000-0000-0000-00000000000c','nouveau@x.fr','{}');
UPDATE membres SET actif = true, role = 'ADMINISTRATEUR', proprietaire = true WHERE email = 'admin@x.fr';
UPDATE membres SET actif = true WHERE email = 'lecteur@x.fr';

SET ROLE authenticated;

-- Admin : réserve une semaine (lundi → vendredi), le week-end qui suit et une autre semaine
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000a',false);
INSERT INTO reservations (debut, fin, type, occupant) VALUES
 ('2027-01-04','2027-01-08','SEMAINE','Famille Martin'),
 ('2027-01-09','2027-01-10','WEEK_END','Paul'),
 ('2027-01-11','2027-01-15','SEMAINE','Cousins Durand');
DO $$ BEGIN
  IF (SELECT count(*) FROM reservations) <> 3 THEN RAISE EXCEPTION 'réservations manquantes'; END IF;
  IF (SELECT cree_par FROM reservations WHERE occupant = 'Paul') <> auth.uid() THEN RAISE EXCEPTION 'cree_par non renseigné'; END IF;
  -- Chevauchement refusé
  BEGIN
    INSERT INTO reservations (debut, fin, occupant) VALUES ('2027-01-07','2027-01-08','Intrus');
    RAISE EXCEPTION 'chevauchement accepté';
  EXCEPTION WHEN exclusion_violation THEN NULL; END;
  -- Dates incohérentes refusées
  BEGIN
    INSERT INTO reservations (debut, fin, occupant) VALUES ('2027-02-10','2027-02-09','À l''envers');
    RAISE EXCEPTION 'fin avant début acceptée';
  EXCEPTION WHEN check_violation THEN NULL; END;
  -- Occupant obligatoire
  BEGIN
    INSERT INTO reservations (debut, fin, occupant) VALUES ('2027-03-01','2027-03-03','  ');
    RAISE EXCEPTION 'occupant vide accepté';
  EXCEPTION WHEN check_violation THEN NULL; END;
  -- Modification et suppression
  UPDATE reservations SET note = 'Arrivée tardive' WHERE occupant = 'Paul';
  IF (SELECT note FROM reservations WHERE occupant = 'Paul') <> 'Arrivée tardive' THEN RAISE EXCEPTION 'modification admin refusée'; END IF;
  -- Le dernier administrateur ne peut pas se rétrograder
  BEGIN
    UPDATE membres SET role = 'LECTEUR' WHERE id = auth.uid();
    RAISE EXCEPTION 'dernier admin rétrogradé';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'Il doit rester%' THEN RAISE; END IF;
  END;
  -- Active le nouveau compte
  UPDATE membres SET actif = true, prenom = 'Léa' WHERE email = 'nouveau@x.fr';
END $$;

-- Lecteur : voit le planning et son seul profil, ne modifie rien
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000b',false);
DO $$ DECLARE n INT; BEGIN
  IF (SELECT count(*) FROM reservations) <> 3 THEN RAISE EXCEPTION 'lecteur ne voit pas les réservations'; END IF;
  IF (SELECT count(*) FROM membres) <> 1 THEN RAISE EXCEPTION 'lecteur voit la liste des membres'; END IF;
  BEGIN
    INSERT INTO reservations (debut, fin, occupant) VALUES ('2027-04-01','2027-04-03','Moi');
    RAISE EXCEPTION 'lecteur a pu réserver';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  UPDATE reservations SET occupant = 'Pirate'; GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'lecteur a modifié une réservation'; END IF;
  DELETE FROM reservations; GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'lecteur a supprimé une réservation'; END IF;
  UPDATE membres SET role = 'ADMINISTRATEUR' WHERE id = auth.uid(); GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'lecteur s''est promu administrateur'; END IF;
END $$;

-- Compte désactivé : ne voit que son profil
RESET ROLE;
UPDATE membres SET actif = false WHERE email = 'nouveau@x.fr';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000c',false);
DO $$ BEGIN
  IF (SELECT count(*) FROM reservations) <> 0 THEN RAISE EXCEPTION 'inactif voit les réservations'; END IF;
  IF (SELECT count(*) FROM membres) <> 1 THEN RAISE EXCEPTION 'inactif voit les autres membres'; END IF;
END $$;

-- Admin propriétaire : promeut un second administrateur, peut alors se rétrograder ; suppression d'une réservation
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000a',false);
DO $$ DECLARE n INT; BEGIN
  UPDATE membres SET role = 'ADMINISTRATEUR' WHERE email = 'lecteur@x.fr';
  DELETE FROM reservations WHERE occupant = 'Paul'; GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION 'admin ne peut pas supprimer'; END IF;
  UPDATE membres SET role = 'LECTEUR' WHERE id = auth.uid();
END $$;

-- Anne est maintenant lectrice : ne lit plus le journal
DO $$ BEGIN
  IF (SELECT count(*) FROM journal) <> 0 THEN RAISE EXCEPTION 'lecteur lit le journal'; END IF;
END $$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000b',false);
-- Journal : un administrateur non propriétaire ne le lit pas ; personne ne le modifie
DO $$ BEGIN
  IF (SELECT count(*) FROM journal) <> 0 THEN RAISE EXCEPTION 'admin non propriétaire lit le journal'; END IF;
END $$;
DO $$ DECLARE n INT; BEGIN
  BEGIN
    DELETE FROM journal;
    RAISE EXCEPTION 'journal effaçable';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  BEGIN
    INSERT INTO journal (auteur, action, objet, objet_id) VALUES ('Faux', 'AJOUT', 'MEMBRE', 'x');
    RAISE EXCEPTION 'journal falsifiable';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;

-- Un administrateur non propriétaire n'ajoute pas de membre
DO $$ BEGIN
  BEGIN PERFORM ajouter_membre('Claire', 'motdepasse1', 'Claire', 'Durand', 'LECTEUR'); RAISE EXCEPTION 'admin non propriétaire a ajouté un membre';
  EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT LIKE 'Seul Mathieu%' THEN RAISE; END IF; END;
END $$;
SET ROLE authenticated;
-- Un lecteur ne peut pas ajouter de membre
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000a',false);
DO $$ BEGIN
  BEGIN PERFORM ajouter_membre('pirate', 'motdepasse1', '', '', 'ADMINISTRATEUR'); RAISE EXCEPTION 'lecteur a ajouté un membre';
  EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT LIKE 'Seul Mathieu%' THEN RAISE; END IF; END;
  BEGIN PERFORM definir_mot_de_passe('00000000-0000-0000-0000-00000000000b', 'motdepasse1'); RAISE EXCEPTION 'lecteur a changé un mot de passe';
  EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT LIKE 'Seul Mathieu%' THEN RAISE; END IF; END;
  -- mais il change le sien
  PERFORM definir_mot_de_passe(auth.uid(), 'monnouveaumdp');
  IF (SELECT count(*) FROM membres) <> 1 THEN RAISE EXCEPTION 'lecteur voit les autres membres'; END IF;
END $$;

-- Seul le propriétaire (Anne ici, Mathieu en production) nomme et gère les administrateurs
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','',false); -- tableau de bord Supabase
UPDATE membres SET role = 'ADMINISTRATEUR' WHERE email = 'admin@x.fr';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000a',false);
-- Le propriétaire lit le journal : tout est tracé avec l'auteur
DO $$ BEGIN
  IF (SELECT count(*) FROM journal WHERE objet = 'RESERVATION' AND action = 'AJOUT' AND auteur = 'Anne Martin') <> 3 THEN RAISE EXCEPTION 'ajouts non journalisés'; END IF;
  IF NOT EXISTS (SELECT 1 FROM journal WHERE objet = 'RESERVATION' AND action = 'MODIFICATION' AND avant->>'note' = '' AND apres->>'note' = 'Arrivée tardive') THEN RAISE EXCEPTION 'modification non journalisée'; END IF;
  IF NOT EXISTS (SELECT 1 FROM journal WHERE objet = 'RESERVATION' AND action = 'SUPPRESSION' AND avant->>'occupant' = 'Paul') THEN RAISE EXCEPTION 'suppression non journalisée'; END IF;
  IF NOT EXISTS (SELECT 1 FROM journal WHERE objet = 'MEMBRE' AND action = 'MODIFICATION' AND apres->>'role' = 'LECTEUR' AND avant->>'role' = 'ADMINISTRATEUR') THEN RAISE EXCEPTION 'changement de rôle non journalisé'; END IF;
  IF EXISTS (SELECT 1 FROM journal WHERE action = 'MODIFICATION' AND avant = apres) THEN RAISE EXCEPTION 'modification vide journalisée'; END IF;
END $$;
-- Ajout de membres depuis l'application par le propriétaire
DO $$ DECLARE v UUID; BEGIN
  v := ajouter_membre('Claire', 'motdepasse1', 'Claire', 'Durand', 'LECTEUR');
  IF NOT EXISTS (SELECT 1 FROM membres WHERE id = v AND email = 'claire@longchamps.local' AND actif AND role = 'LECTEUR' AND prenom = 'Claire') THEN RAISE EXCEPTION 'membre mal créé'; END IF;
  BEGIN PERFORM ajouter_membre('claire', 'autremotdepasse', '', '', 'LECTEUR'); RAISE EXCEPTION 'doublon accepté';
  EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT LIKE 'Ce compte existe%' THEN RAISE; END IF; END;
  BEGIN PERFORM ajouter_membre('court', '1234', '', '', 'LECTEUR'); RAISE EXCEPTION 'mot de passe court accepté';
  EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT LIKE 'Le mot de passe%' THEN RAISE; END IF; END;
  PERFORM definir_mot_de_passe(v, 'nouveaumdp1');
END $$;
RESET ROLE;
-- Vérifié hors application : le journal n'est lisible que du propriétaire
DO $$ DECLARE v UUID := (SELECT id FROM membres WHERE email = 'claire@longchamps.local'); BEGIN
  IF NOT EXISTS (SELECT 1 FROM journal WHERE objet = 'MEMBRE' AND action = 'AJOUT' AND objet_id = v::TEXT AND auteur = 'Anne Martin') THEN RAISE EXCEPTION 'ajout de membre non journalisé'; END IF;
  IF NOT EXISTS (SELECT 1 FROM journal WHERE objet_id = v::TEXT AND apres->>'mot_de_passe' = 'modifié') THEN RAISE EXCEPTION 'changement de mot de passe non journalisé'; END IF;
  IF EXISTS (SELECT 1 FROM journal WHERE apres::TEXT LIKE '%nouveaumdp1%' OR avant::TEXT LIKE '%nouveaumdp1%') THEN RAISE EXCEPTION 'mot de passe en clair dans le journal'; END IF;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM auth.users WHERE email = 'claire@longchamps.local' AND encrypted_password = extensions.crypt('nouveaumdp1', encrypted_password)) THEN RAISE EXCEPTION 'mot de passe non changé'; END IF;
END $$;
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000a',false);
DO $$ BEGIN
  PERFORM ajouter_membre('second', 'motdepasse1', 'Second', 'Admin', 'ADMINISTRATEUR');
  IF NOT EXISTS (SELECT 1 FROM membres WHERE email = 'second@longchamps.local' AND role = 'ADMINISTRATEUR') THEN RAISE EXCEPTION 'propriétaire ne peut pas créer d''admin'; END IF;
END $$;
SELECT set_config('test.claire', (SELECT id::TEXT FROM membres WHERE email = 'claire@longchamps.local'), false);
-- Paul, administrateur non propriétaire : ne voit que son compte, ne gère aucun membre, change son mot de passe
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000b',false);
DO $$ DECLARE n INT; BEGIN
  IF (SELECT count(*) FROM membres) <> 1 THEN RAISE EXCEPTION 'admin non propriétaire voit les autres membres'; END IF;
  BEGIN PERFORM ajouter_membre('pirate2', 'motdepasse1', '', '', 'LECTEUR'); RAISE EXCEPTION 'admin non propriétaire a créé un membre';
  EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT LIKE 'Seul Mathieu%' THEN RAISE; END IF; END;
  UPDATE membres SET role = 'ADMINISTRATEUR' WHERE email = 'claire@longchamps.local'; GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'admin non propriétaire a promu'; END IF;
  UPDATE membres SET actif = false WHERE email = 'claire@longchamps.local'; GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'admin non propriétaire a désactivé un lecteur'; END IF;
  DELETE FROM membres WHERE email = 'second@longchamps.local'; GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'admin non propriétaire a supprimé un membre'; END IF;
  UPDATE membres SET proprietaire = true, prenom = 'Paulo' WHERE id = auth.uid(); GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'admin non propriétaire a modifié sa fiche'; END IF;
  BEGIN PERFORM definir_mot_de_passe(current_setting('test.claire')::UUID, 'motdepasse2'); RAISE EXCEPTION 'admin non propriétaire a changé le mot de passe d''un lecteur';
  EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT LIKE 'Seul Mathieu%' THEN RAISE; END IF; END;
  BEGIN PERFORM definir_mot_de_passe('00000000-0000-0000-0000-00000000000a', 'motdepasse2'); RAISE EXCEPTION 'admin non propriétaire a changé le mot de passe du propriétaire';
  EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT LIKE 'Seul Mathieu%' THEN RAISE; END IF; END;
  PERFORM definir_mot_de_passe(auth.uid(), 'monmotdepasse');
END $$;
-- Le propriétaire, lui, gère les administrateurs
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000a',false);
DO $$ BEGIN
  UPDATE membres SET role = 'LECTEUR' WHERE email = 'second@longchamps.local';
  UPDATE membres SET role = 'ADMINISTRATEUR' WHERE email = 'claire@longchamps.local';
  PERFORM definir_mot_de_passe('00000000-0000-0000-0000-00000000000b', 'motdepasse4');
  BEGIN UPDATE membres SET proprietaire = false WHERE id = auth.uid(); RAISE EXCEPTION 'propriétaire changé depuis l''application';
  EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT LIKE 'Le propriétaire%' THEN RAISE; END IF; END;
END $$;

-- Récapitulatif : montant et paiement, réservés aux administrateurs et tracés au journal
DO $$ DECLARE v BIGINT; BEGIN
  INSERT INTO reservations (debut, fin, type, occupant) VALUES ('2027-07-05','2027-07-09','SEMAINE','Famille Durand') RETURNING id INTO v;
  INSERT INTO paiements (reservation_id, montant) VALUES (v, 450) ON CONFLICT (reservation_id) DO UPDATE SET montant = EXCLUDED.montant;
  INSERT INTO paiements (reservation_id, paye) VALUES (v, true) ON CONFLICT (reservation_id) DO UPDATE SET paye = EXCLUDED.paye;
  IF NOT EXISTS (SELECT 1 FROM paiements WHERE reservation_id = v AND montant = 450 AND paye) THEN RAISE EXCEPTION 'paiement non enregistré'; END IF;
  IF (SELECT count(*) FROM journal WHERE objet = 'RESERVATION' AND objet_id = v::TEXT AND action = 'MODIFICATION') <> 2 THEN RAISE EXCEPTION 'paiement mal journalisé'; END IF;
  IF NOT EXISTS (SELECT 1 FROM journal WHERE objet_id = v::TEXT AND avant->>'montant' IS NULL AND (apres->>'montant')::NUMERIC = 450 AND apres->>'occupant' = 'Famille Durand') THEN RAISE EXCEPTION 'montant non journalisé'; END IF;
  IF NOT EXISTS (SELECT 1 FROM journal WHERE objet_id = v::TEXT AND avant->>'paye' = 'false' AND apres->>'paye' = 'true') THEN RAISE EXCEPTION 'paiement non journalisé'; END IF;
  BEGIN INSERT INTO paiements (reservation_id, montant) VALUES (v, -5) ON CONFLICT (reservation_id) DO UPDATE SET montant = EXCLUDED.montant; RAISE EXCEPTION 'montant négatif accepté';
  EXCEPTION WHEN check_violation THEN NULL; END;
END $$;
SELECT set_config('request.jwt.claim.sub', (SELECT id::TEXT FROM membres WHERE email = 'second@longchamps.local'), false);
DO $$ DECLARE n INT; BEGIN
  IF (SELECT count(*) FROM reservations WHERE occupant = 'Famille Durand') <> 1 THEN RAISE EXCEPTION 'lecteur ne voit pas la réservation'; END IF;
  IF (SELECT count(*) FROM paiements) <> 0 THEN RAISE EXCEPTION 'lecteur voit les montants'; END IF;
  UPDATE paiements SET paye = false; GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'lecteur a modifié un paiement'; END IF;
  BEGIN INSERT INTO paiements (reservation_id, montant) SELECT id, 1 FROM reservations WHERE occupant = 'Famille Durand'; RAISE EXCEPTION 'lecteur a saisi un montant';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000a',false);
DO $$ BEGIN
  DELETE FROM reservations WHERE occupant = 'Famille Durand';
  IF EXISTS (SELECT 1 FROM paiements) THEN RAISE EXCEPTION 'paiement orphelin'; END IF;
END $$;

-- Jour de changement : départ le matin, arrivée l'après-midi ; jamais de nuit partagée
DO $$ BEGIN
  INSERT INTO reservations (debut, fin, type, occupant) VALUES ('2028-03-06','2028-03-10','SEMAINE','Semaine A');
  INSERT INTO reservations (debut, fin, type, occupant) VALUES ('2028-03-10','2028-03-12','AUTRE','Arrivée vendredi');
  INSERT INTO reservations (debut, fin, type, occupant) VALUES ('2028-03-01','2028-03-06','AUTRE','Départ lundi');
  BEGIN
    INSERT INTO reservations (debut, fin, occupant) VALUES ('2028-03-10','2028-03-10','Troisième le vendredi');
    RAISE EXCEPTION 'trois réservations le même jour';
  EXCEPTION WHEN exclusion_violation THEN NULL; END;
  BEGIN
    INSERT INTO reservations (debut, fin, occupant) VALUES ('2028-03-09','2028-03-11','Nuit partagée');
    RAISE EXCEPTION 'nuit partagée acceptée';
  EXCEPTION WHEN exclusion_violation THEN NULL; END;
  DELETE FROM reservations WHERE debut >= '2028-03-01' AND debut < '2028-04-01';
END $$;

-- ---------- Nuitées saisies dans la réservation ----------
DO $$
BEGIN
  INSERT INTO reservations (debut, fin, occupant, nuitees) VALUES ('2029-01-01','2029-01-05','Nuitées', 16);
  IF (SELECT nuitees FROM reservations WHERE occupant = 'Nuitées') <> 16 THEN RAISE EXCEPTION 'nuitées non enregistrées'; END IF;
  BEGIN
    UPDATE reservations SET nuitees = -1 WHERE occupant = 'Nuitées';
    RAISE EXCEPTION 'nuitées négatives acceptées';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  INSERT INTO reservations (debut, fin, occupant) VALUES ('2029-02-05','2029-02-09','Sans nuitées');
  IF (SELECT nuitees FROM reservations WHERE occupant = 'Sans nuitées') <> 0 THEN RAISE EXCEPTION 'nuitées par défaut différentes de 0'; END IF;
  IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'reservations' AND column_name = 'nb_occupants') THEN RAISE EXCEPTION 'nombre d''occupants encore présent'; END IF;
  DELETE FROM reservations WHERE occupant IN ('Nuitées', 'Sans nuitées');
  RAISE NOTICE 'Nuitées : OK';
END $$;

-- ---------- Familles ----------
DO $$
DECLARE n INT;
BEGIN
  INSERT INTO reservations (debut, fin, occupant) VALUES ('2029-01-01','2029-01-05','paul martin ');
  INSERT INTO reservations (debut, fin, occupant, famille) VALUES ('2029-02-05','2029-02-09','Voisins', 'DENIS_EVELYNE');
  IF (SELECT famille FROM reservations WHERE occupant = 'paul martin ') <> 'AUTRE' THEN RAISE EXCEPTION 'famille par défaut différente de AUTRE'; END IF;
  UPDATE membres SET prenom = 'Paul', nom = 'Martin', role = 'LECTEUR', famille = 'BRUNO_VERO' WHERE email = 'lecteur@x.fr';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION 'famille du membre non modifiée'; END IF;
  IF (SELECT famille FROM reservations WHERE occupant = 'paul martin ') <> 'BRUNO_VERO' THEN RAISE EXCEPTION 'famille du membre non reportée'; END IF;
  IF (SELECT famille FROM reservations WHERE occupant = 'Voisins') <> 'DENIS_EVELYNE' THEN RAISE EXCEPTION 'famille d''un autre occupant modifiée'; END IF;
END $$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000b',false);
DO $$
DECLARE n INT;
BEGIN
  UPDATE membres SET famille = 'AUTRE'; GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'un membre a changé sa famille'; END IF;
  UPDATE reservations SET famille = 'AUTRE'; GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN RAISE EXCEPTION 'un lecteur a changé la famille d''une réservation'; END IF;
END $$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000000a',false);
DELETE FROM reservations WHERE occupant IN ('paul martin ', 'Voisins');

\echo 'TOUS LES SCÉNARIOS PASSENT'
