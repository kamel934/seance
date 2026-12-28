/** Les chaînes en direct : groupes, zapping, et mesures du guide TV. */
import type { Chaine } from './catalogue';
import type { Programme } from './xtream';

/** « favoris », « toutes », ou l’identifiant d’une catégorie. */
export type Groupe = string;

const parNumero = new WeakMap<readonly Chaine[], Chaine[]>();
function ranger(chaines: readonly Chaine[]): Chaine[] {
  let l = parNumero.get(chaines);
  if (!l) parNumero.set(chaines, (l = [...chaines].sort((a, b) => a.numero - b.numero)));
  return l;
}

/** Les favorites gardent l’ordre choisi, les autres groupes celui du fournisseur. */
export function chainesDuGroupe(chaines: readonly Chaine[], groupe: Groupe, favorites: readonly string[]): Chaine[] {
  const rangees = ranger(chaines);
  if (groupe === 'toutes') return rangees;
  if (groupe === 'favoris') {
    const rang = new Map(favorites.map((id, i) => [id, i]));
    return rangees.filter((c) => rang.has(c.id)).sort((a, b) => (rang.get(a.id) ?? 0) - (rang.get(b.id) ?? 0));
  }
  return rangees.filter((c) => c.categories.includes(groupe));
}

/** Chaîne suivante ou précédente ; après la dernière, on revient à la première. */
export function voisine(chaines: readonly Chaine[], id: string, pas: 1 | -1): Chaine | undefined {
  const i = chaines.findIndex((c) => c.id === id);
  return i < 0 ? chaines[0] : chaines[(i + pas + chaines.length) % chaines.length];
}

const MINUTE = 60_000;
export const DEMI_HEURE = 30 * MINUTE;
/** Largeur d’une minute dans le guide, en points. */
export const PAR_MINUTE = 4.4;

/** Début du guide : la demi-heure en cours. */
export function demiHeure(t: number): number {
  const d = new Date(t);
  return d.setMinutes(d.getMinutes() < 30 ? 0 : 30, 0, 0);
}

export const largeurDe = (ms: number) => (ms / MINUTE) * PAR_MINUTE;

export interface Case {
  /** Absent : un trou dans le guide. */
  programme?: Programme;
  x: number;
  largeur: number;
}

/** Découpe une ligne du guide entre deux heures ; les cases se suivent sans jamais se superposer. */
export function decouper(programmes: readonly Programme[], de: number, a: number): Case[] {
  const cases: Case[] = [];
  let t = de;
  for (const [i, programme] of programmes.entries()) {
    const debut = Math.max(programme.debut, t);
    // Quand deux programmes se chevauchent, c’est le début du suivant qui fait foi.
    const suivant = programmes[i + 1]?.debut ?? Infinity;
    const fin = Math.min(programme.fin, a, suivant > programme.debut ? suivant : Infinity);
    if (fin <= debut) continue;
    if (debut - t >= MINUTE) cases.push({ x: largeurDe(t - de), largeur: largeurDe(debut - t) });
    cases.push({ programme, x: largeurDe(debut - de), largeur: largeurDe(fin - debut) });
    t = fin;
    if (t >= a) break;
  }
  if (!cases.length) cases.push({ x: 0, largeur: largeurDe(a - de) });
  return cases;
}
