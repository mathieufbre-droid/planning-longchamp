import { test } from "node:test";
import assert from "node:assert/strict";
import { couleurFamille, FAMILLES, libelleFamille, regrouperOccupants } from "./familles.ts";

test("une couleur différente par famille", () => {
  assert.equal(new Set(FAMILLES.map((f) => f.couleur)).size, 4);
  assert.equal(couleurFamille(undefined), couleurFamille("AUTRE"));
  assert.equal(libelleFamille("DENIS_EVELYNE"), "Famille Denis Evelyne");
});

test("occupants regroupés malgré la casse, famille de la réservation la plus récente", () => {
  const o = regrouperOccupants([
    { occupant: "Paul", famille: "AUTRE" }, { occupant: "Anne", famille: "AUTRE" }, { occupant: "paul ", famille: "BRUNO_VERO" },
  ]);
  assert.deepEqual(o.map((x) => [x.nom, x.nb, x.famille]), [["Anne", 1, "AUTRE"], ["paul", 2, "BRUNO_VERO"]]);
  assert.deepEqual(o[1].variantes, ["Paul", "paul "]);
});
