/** Séries suivies : quels épisodes sont arrivés depuis la dernière fois ? */
import type { Avancements } from './reprise';

export interface Suivi {
  /** « saison:numéro » des épisodes déjà connus. */
  connus: string[];
  nouveaux: string[];
  /** Date du dernier ajout annoncé par le fournisseur quand on a regardé. */
  ajout: number;
  /** Quand on a regardé. */
  lu: number;
  /** Quand les derniers nouveaux sont arrivés. */
  depuis?: number;
}

type Numero = { saison: number; numero: number };
export const cleEpisode = (e: Numero) => `${e.saison}:${e.numero}`;
const perimes = (s: Suivi, maintenant: number) => maintenant - (s.depuis ?? 0) > FRAICHEUR;

/** Passé ce délai, un épisode n’est plus une nouvelle. */
const FRAICHEUR = 14 * 86_400_000;

/** Compare avec ce qu’on connaissait. La première fois, rien n’est nouveau. */
export function comparer(avant: Suivi | undefined, episodes: readonly Numero[], ajout: number, maintenant: number): Suivi {
  const cles = [...new Set(episodes.map(cleEpisode))];
  if (!cles.length) return { connus: [], nouveaux: [], ...avant, ajout, lu: maintenant };
  const connus = new Set([...(avant?.connus ?? []), ...(avant && perimes(avant, maintenant) ? avant.nouveaux : [])]);
  const reste = cles.filter((c) => connus.has(c));
  // Plus rien en commun : la série a été renumérotée, pas prolongée d’un coup.
  if (!avant || !reste.length) return { connus: cles, nouveaux: [], ajout, lu: maintenant };
  const nouveaux = cles.filter((c) => !connus.has(c));
  const arrivee = nouveaux.some((c) => !avant.nouveaux.includes(c));
  return { connus: reste, nouveaux, ajout, lu: maintenant, ...(nouveaux.length ? { depuis: arrivee ? maintenant : avant.depuis } : {}) };
}

/** Celles de Ma liste, et celles que l’on regarde. */
export function seriesSuivies(maListe: readonly string[], avancements: Avancements): string[] {
  const commencees = Object.values(avancements)
    .filter((a) => a.genre === 'episode')
    .sort((a, b) => b.date - a.date)
    .map((a) => a.id);
  return [...new Set([...maListe.flatMap((c) => (c.startsWith('serie:') ? c.slice('serie:'.length) : [])), ...commencees])];
}

/** Ce qu’il reste d’inédit : un épisode commencé ou vu n’est plus une nouvelle. */
export function inedits(id: string, s: Suivi | undefined, avancements: Avancements, maintenant: number): Numero[] {
  if (!s || perimes(s, maintenant)) return [];
  return s.nouveaux
    .filter((c) => {
      const a = avancements[`serie:${id}:${c}`];
      return !a?.vu && !a?.position;
    })
    .map((c) => ({ saison: Number(c.split(':')[0]), numero: Number(c.split(':')[1]) }))
    .sort((a, b) => a.saison - b.saison || a.numero - b.numero);
}

export const direInedits = (l: readonly Numero[]): string => (l.length === 1 && l[0] ? `S${l[0].saison} É${l[0].numero}` : `${l.length} épisodes`);
