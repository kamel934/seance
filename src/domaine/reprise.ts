/** Où l’on s’est arrêté, et ce qu’il faut regarder ensuite. Positions et durées en secondes. */

export interface Repere {
  genre: 'film' | 'episode';
  /** Film ou série. */
  id: string;
  titre: string;
  image?: string;
  saison?: number;
  numero?: number;
  titreEpisode?: string;
}

export interface Avancement extends Repere {
  position: number;
  duree: number;
  date: number;
  vu: boolean;
}
export type Avancements = Record<string, Avancement>;

export const cle = (r: Pick<Repere, 'genre' | 'id' | 'saison' | 'numero'>): string => (r.genre === 'film' ? `film:${r.id}` : `serie:${r.id}:${r.saison}:${r.numero}`);

const SEUIL = 30;

/** Terminé à 92 %, ou à moins de trois minutes de la fin : le reste est le générique. */
export const estVu = (position: number, duree: number): boolean => duree > 0 && (position / duree >= 0.92 || duree - position < Math.min(180, duree / 3));

export const progression = (a: Pick<Avancement, 'position' | 'duree'>): number => (a.duree > 0 ? Math.min(1, a.position / a.duree) : 0);

/** Enregistre la position. `suivant` : l’épisode à proposer si celui-ci est terminé. */
export function noter(avancements: Avancements, repere: Repere, position: number, duree: number, date: number, suivant?: Repere): Avancements {
  const k = cle(repere);
  const vu = estVu(position, duree);
  // Ouvrir un instant un titre jamais commencé, ou déjà vu, n’y change rien.
  if (position < SEUIL && !vu && (avancements[k]?.vu ?? true)) return avancements;
  const suite = { ...avancements, [k]: { ...repere, position: vu ? 0 : position, duree, date, vu } };
  if (vu && suivant) {
    // Toujours daté juste après celui-ci, pour rester l’épisode proposé pendant tout le générique.
    const deja = avancements[cle(suivant)];
    suite[cle(suivant)] = { ...(deja && !deja.vu ? deja : { ...suivant, position: 0, duree: 0, vu: false }), date: date + 1 };
  }
  return suite;
}

const parDate = (a: Avancement, b: Avancement) => b.date - a.date;

/** Films et séries en cours, du plus récent au plus ancien. */
export function aReprendre(avancements: Avancements): Avancement[] {
  const series = new Set<string>();
  return Object.values(avancements)
    .sort(parDate)
    .filter((a) => {
      if (a.genre === 'film') return !a.vu;
      if (series.has(a.id)) return false;
      series.add(a.id);
      return !a.vu;
    });
}

export interface AVoir<E> {
  episode: E;
  position: number;
  /** La série est déjà commencée. */
  commence: boolean;
}

export function episodeAVoir<E extends { saison: number; numero: number }>(episodes: E[], avancements: Avancements, serie: string): AVoir<E> | undefined {
  const premier = episodes[0];
  if (!premier) return undefined;
  const dernier = Object.values(avancements).filter((a) => a.genre === 'episode' && a.id === serie).sort(parDate)[0];
  const i = dernier ? episodes.findIndex((e) => e.saison === dernier.saison && e.numero === dernier.numero) : -1;
  const episode = i < 0 ? undefined : dernier?.vu ? episodes[i + 1] : episodes[i];
  if (!episode || !dernier) return { episode: premier, position: 0, commence: false };
  return { episode, position: dernier.vu ? 0 : dernier.position, commence: true };
}
