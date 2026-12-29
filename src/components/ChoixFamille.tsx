import { couleurFamille, FAMILLES, type Famille } from "@/lib/familles";

/** Liste déroulante avec la pastille de couleur de la famille (page Membres). */
export function ListeFamille({ valeur, onChanger, libelle, className = "" }: { valeur: Famille; onChanger: (f: Famille) => void; libelle?: string; className?: string }) {
  return (
    <span className="flex items-center gap-2">
      <span aria-hidden className={`w-3 h-3 shrink-0 rounded-full ${couleurFamille(valeur)}`} />
      <select value={valeur} onChange={(e) => onChanger(e.target.value as Famille)} aria-label={libelle} className={`min-w-0 p-2 border border-slate-300 rounded text-sm ${className}`}>
        {FAMILLES.map((f) => <option key={f.code} value={f.code}>{f.libelle}</option>)}
      </select>
    </span>
  );
}

/** Une famille à cocher parmi les quatre. */
export function CasesFamille({ nom, valeur, onChanger, disabled, className = "" }: {
  /** Nom du groupe de cases, unique dans la page */
  nom: string; valeur: Famille; onChanger: (f: Famille) => void; disabled?: boolean; className?: string;
}) {
  return (
    <div className={className}>
      {FAMILLES.map((f) => (
        <label key={f.code} className={`flex items-center gap-1.5 text-xs sm:text-sm ${disabled ? "" : "cursor-pointer"} ${valeur === f.code ? "font-semibold" : "text-slate-600"}`}>
          <input type="radio" name={nom} value={f.code} checked={valeur === f.code} disabled={disabled} onChange={() => onChanger(f.code)} className="shrink-0" />
          <span aria-hidden className={`w-3 h-3 shrink-0 rounded-full ${f.couleur}`} />
          {f.libelle}
        </label>
      ))}
    </div>
  );
}
