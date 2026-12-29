// Familles : chaque utilisateur et chaque réservation est rattaché à une famille, qui donne sa couleur sur le planning.
export type Famille = "BRUNO_VERO" | "DENIS_EVELYNE" | "PIERRE_CATHERINE" | "AUTRE";

export const FAMILLES: { code: Famille; libelle: string; couleur: string }[] = [
  { code: "BRUNO_VERO", libelle: "Famille Bruno Vero", couleur: "bg-sky-700" },
  { code: "DENIS_EVELYNE", libelle: "Famille Denis Evelyne", couleur: "bg-orange-600" },
  { code: "PIERRE_CATHERINE", libelle: "Famille Pierre Catherine", couleur: "bg-emerald-700" },
  { code: "AUTRE", libelle: "Autre", couleur: "bg-slate-500" },
];

const trouver = (code: unknown) => FAMILLES.find((f) => f.code === code) ?? FAMILLES[FAMILLES.length - 1];
export const couleurFamille = (code: unknown) => trouver(code).couleur;
export const libelleFamille = (code: unknown) => trouver(code).libelle;

/** Même occupant malgré les majuscules et les espaces autour du nom. */
export const cleOccupant = (nom: string) => nom.trim().toLowerCase();

export interface Occupant {
  cle: string;
  nom: string;
  /** Orthographes rencontrées dans les réservations */
  variantes: string[];
  nb: number;
  /** Famille de la réservation la plus récente */
  famille: Famille;
}

/** Les occupants distincts, par ordre alphabétique ; les réservations sont attendues de la plus ancienne à la plus récente. */
export function regrouperOccupants(reservations: { occupant: string; famille: Famille }[]): Occupant[] {
  const parCle = new Map<string, Occupant>();
  for (const { occupant, famille } of reservations) {
    const cle = cleOccupant(occupant);
    const o = parCle.get(cle);
    if (!o) parCle.set(cle, { cle, nom: occupant.trim(), variantes: [occupant], nb: 1, famille });
    else {
      o.nb++;
      o.nom = occupant.trim();
      o.famille = famille;
      if (!o.variantes.includes(occupant)) o.variantes.push(occupant);
    }
  }
  return [...parCle.values()].sort((a, b) => a.nom.localeCompare(b.nom, "fr"));
}
