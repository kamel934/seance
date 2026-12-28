import { useEffect, useMemo } from 'react';
import { create } from 'zustand';
import { comparerVersions, type EpisodeListe, type Film, type Serie, type Version } from '@/domaine/catalogue';
import type { AccesXtream } from '@/domaine/source';
import { completerFiche, type FicheTmdb } from '@/domaine/tmdb';
import { ficheFilm, ficheSerie, type Fiche } from '@/domaine/xtream';
import { useSources } from './sources';
import { useFicheTmdb, useTmdb } from './tmdb';

export interface Episode {
  saison: number;
  numero: number;
  titre?: string;
  resume?: string;
  image?: string;
  duree?: number;
  versions: Version[];
}

export interface FicheComplete extends Fiche, Partial<Pick<FicheTmdb, 'tmdb' | 'acteurs' | 'saga'>> {
  chargement: boolean;
  /** Le serveur n’a pas répondu : la fiche sera redemandée à la prochaine ouverture. */
  panne?: boolean;
  episodes?: Episode[];
}

/** Fiches déjà ouvertes : « film:id », « serie:id ». */
const useFiches = create<Record<string, FicheComplete>>()(() => ({}));
const demandees = new Set<string>();
/** Série du catalogue dont vient chaque fiche : après une actualisation, ce n’est plus la même. */
const origines = new Map<string, Serie>();
const enRoute = new Map<string, Serie>();

const accesDe = (v: Version | undefined): AccesXtream | undefined => {
  const a = useSources.getState().sources.find((s) => s.id === v?.source)?.acces;
  return a?.genre === 'xtream' ? a : undefined;
};

export async function chargerFicheFilm(f: Film): Promise<FicheComplete> {
  const cle = `film:${f.id}`;
  const connue = useFiches.getState()[cle];
  if (connue && !connue.panne) return connue;
  let fiche: Fiche = {};
  let panne = false;
  // La meilleure version n’a pas toujours de fiche : on regarde les suivantes.
  for (const v of f.versions.slice(0, 4)) {
    const acces = accesDe(v);
    if (!acces || !v.flux) continue;
    try {
      fiche = { ...(await ficheFilm(acces, v.flux)), ...fiche };
    } catch {
      panne = true;
    }
    if (fiche.resume && fiche.fond) break;
  }
  const complete = { ...fiche, chargement: false, panne: panne && !fiche.resume };
  useFiches.setState({ [cle]: complete });
  return complete;
}

/** Réunit les épisodes des différentes copies d’une série. */
function reunirEpisodes(listes: { version: Version; episodes: (Omit<Episode, 'versions'> & Pick<Version, 'flux' | 'adresse' | 'ext'>)[] }[]): Episode[] {
  const parNumero = new Map<string, Episode>();
  for (const { version, episodes } of listes)
    for (const { flux, adresse, ext, ...e } of episodes) {
      const cle = `${e.saison}:${e.numero}`;
      const v: Version = { ...version, flux, adresse, ext };
      const deja = parNumero.get(cle);
      if (deja) {
        deja.titre ??= e.titre;
        deja.resume ??= e.resume;
        deja.image ??= e.image;
        deja.duree ??= e.duree;
        deja.versions.push(v);
      } else parNumero.set(cle, { ...e, versions: [v] });
    }
  const tous = [...parNumero.values()].sort((a, b) => a.saison - b.saison || a.numero - b.numero);
  for (const e of tous) e.versions.sort(comparerVersions);
  return tous;
}

const depuisListe = (episodes: EpisodeListe[]) => episodes.map((e) => ({ version: e.version, episodes: [{ saison: e.saison, numero: e.numero, titre: e.titre, image: e.image, flux: e.version.flux, adresse: e.version.adresse, ext: e.version.ext }] }));

export async function chargerFicheSerie(s: Serie): Promise<FicheComplete> {
  const cle = `serie:${s.id}`;
  const connue = useFiches.getState()[cle];
  if (connue && !connue.panne && !connue.chargement && origines.get(cle) === s) return connue;
  enRoute.set(cle, s);
  let fiche: Fiche = {};
  const listes: Parameters<typeof reunirEpisodes>[0] = depuisListe(s.episodes ?? []);
  const lues = await Promise.all(
    s.versions.slice(0, 4).map(async (version) => {
      const acces = accesDe(version);
      return acces && version.flux ? { version, fiche: await ficheSerie(acces, version.flux).catch(() => undefined) } : undefined;
    }),
  );
  for (const l of lues) {
    if (!l?.fiche) continue;
    const { episodes, ...reste } = l.fiche;
    fiche = { ...reste, ...fiche };
    listes.push({ version: l.version, episodes });
  }
  const episodes = reunirEpisodes(listes);
  const panne = !episodes.length && lues.some((l) => l && !l.fiche);
  // Le serveur ne répond plus : mieux vaut les épisodes d’avant, sans ceux des sources retirées depuis.
  const gardes = panne ? (connue?.episodes ?? []).map((e) => ({ ...e, versions: e.versions.filter((v) => s.versions.some((x) => x.source === v.source)) })).filter((e) => e.versions.length) : [];
  const complete = gardes.length ? { ...connue, episodes: gardes, chargement: false, panne: false } : { ...fiche, episodes, chargement: false, panne };
  // Une demande plus récente est partie entre-temps : c’est elle qui compte.
  if (enRoute.get(cle) !== s) return complete;
  enRoute.delete(cle);
  if (!panne) origines.set(cle, s);
  useFiches.setState({ [cle]: complete });
  return complete;
}

/** Redemande la fiche d’une série au serveur. */
export function recommencer(s: Serie) {
  useFiches.setState({ [`serie:${s.id}`]: { chargement: true } });
  void chargerFicheSerie(s);
}

/** Fiche déjà lue pendant cette visite, sans la demander. */
export function ficheConnue(cle: string): FicheComplete | undefined {
  const fiche = useFiches.getState()[cle];
  return fiche && completerFiche(fiche, useTmdb.getState().fiches[cle] ?? undefined);
}

const ATTENTE: FicheComplete = { chargement: true };

export function useFicheFilm(f: Film | undefined): FicheComplete {
  const cle = f && `film:${f.id}`;
  const fiche = useFiches((e) => (cle ? e[cle] : undefined));
  useEffect(() => {
    if (f && cle && !demandees.has(cle)) {
      demandees.add(cle);
      void chargerFicheFilm(f).finally(() => demandees.delete(cle));
    }
  }, [f, cle]);
  const tmdb = useFicheTmdb('film', f);
  return useMemo(() => completerFiche(fiche ?? ATTENTE, tmdb), [fiche, tmdb]);
}

export function useFicheSerie(s: Serie | undefined): FicheComplete {
  const cle = s && `serie:${s.id}`;
  const fiche = useFiches((e) => (cle ? e[cle] : undefined));
  useEffect(() => {
    if (s && cle && enRoute.get(cle) !== s) void chargerFicheSerie(s);
  }, [s, cle]);
  const tmdb = useFicheTmdb('serie', s);
  return useMemo(() => completerFiche(fiche ?? ATTENTE, tmdb), [fiche, tmdb]);
}
