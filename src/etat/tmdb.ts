/** Fiches de TMDB, si l’utilisateur a donné une clé. Sans elle, l’appli garde les fiches du fournisseur. */
import { useEffect } from 'react';
import { create } from 'zustand';
import type { Film, Serie } from '@/domaine/catalogue';
import { demanderJson } from '@/domaine/reseau';
import { cleValable, creerTmdb, type EpisodeTmdb, type FicheTmdb, type OeuvreSaga, type Tmdb } from '@/domaine/tmdb';
import { secrets } from './stockage';

const CLE = 'tmdb';

interface EtatTmdb {
  /** Relue dans le trousseau. */
  pret: boolean;
  active: boolean;
  /** « film:id » et « serie:id » ; `null` : cherchée, sans résultat sûr. */
  fiches: Record<string, FicheTmdb | null>;
  saisons: Record<string, EpisodeTmdb[]>;
  sagas: Record<number, OeuvreSaga[]>;
}
export const useTmdb = create<EtatTmdb>()(() => ({ pret: false, active: false, fiches: {}, saisons: {}, sagas: {} }));

let client: Tmdb | undefined;
const enRoute = new Set<string>();
const VIDE = { fiches: {}, saisons: {}, sagas: {} };

export async function ouvrirTmdb(): Promise<void> {
  const cle = await secrets.lire(CLE).catch(() => null);
  if (cle) client = creerTmdb(cle, demanderJson);
  useTmdb.setState({ pret: true, active: !!client });
}

/** Rend ce qui ne va pas, ou rien si la clé est acceptée. */
export async function activerTmdb(saisie: string): Promise<string | undefined> {
  const cle = saisie.trim();
  if (!cleValable(cle)) return 'Ce n’est pas une clé TMDB. Copie « Clé d’API » ou « Jeton d’accès en lecture ».';
  const essai = creerTmdb(cle, demanderJson);
  try {
    if (!(await essai.verifier())) return 'TMDB ne reconnaît pas cette clé.';
  } catch {
    return 'TMDB ne répond pas. Vérifie ta connexion, puis réessaie.';
  }
  await secrets.ecrire(CLE, cle);
  client = essai;
  useTmdb.setState({ ...VIDE, active: true });
  return undefined;
}

export async function retirerTmdb(): Promise<void> {
  client = undefined;
  await secrets.effacer(CLE);
  useTmdb.setState({ ...VIDE, active: false });
}

/** Une seule demande à la fois pour la même chose ; une panne laisse la place à un nouvel essai plus tard. */
function demander(cle: string, faire: (t: Tmdb) => Promise<Partial<EtatTmdb>>) {
  const t = client;
  if (!t || enRoute.has(cle)) return;
  enRoute.add(cle);
  faire(t)
    .then((recu) => {
      if (client === t) useTmdb.setState(recu);
    })
    .catch(() => undefined)
    .finally(() => enRoute.delete(cle));
}

/** Fiche TMDB de ce titre. Les titres pour adultes ne sont jamais envoyés. */
export function useFicheTmdb(genre: 'film' | 'serie', oeuvre: Film | Serie | undefined): FicheTmdb | undefined {
  const cle = oeuvre && !oeuvre.adulte ? `${genre}:${oeuvre.id}` : undefined;
  const active = useTmdb((e) => e.active);
  const fiche = useTmdb((e) => (cle ? e.fiches[cle] : undefined));
  useEffect(() => {
    if (!oeuvre || !cle || !active || fiche !== undefined) return;
    demander(cle, async (t) => {
      const id = oeuvre.tmdb ?? (await t.trouver(genre, oeuvre));
      const lue = id ? await t.fiche(genre, id) : null;
      return { fiches: { ...useTmdb.getState().fiches, [cle]: lue } };
    });
  }, [genre, oeuvre, cle, active, fiche]);
  return fiche ?? undefined;
}

export function useSaisonTmdb(id: string | undefined, saison: number): EpisodeTmdb[] | undefined {
  const cle = id && `${id}:${saison}`;
  const episodes = useTmdb((e) => (cle ? e.saisons[cle] : undefined));
  useEffect(() => {
    if (id && cle && !episodes) demander(`saison:${cle}`, async (t) => ({ saisons: { ...useTmdb.getState().saisons, [cle]: await t.saison(id, saison) } }));
  }, [id, cle, saison, episodes]);
  return episodes;
}

export function useSaga(id: number | undefined): OeuvreSaga[] | undefined {
  const films = useTmdb((e) => (id ? e.sagas[id] : undefined));
  useEffect(() => {
    if (id && !films) demander(`saga:${id}`, async (t) => ({ sagas: { ...useTmdb.getState().sagas, [id]: await t.saga(id) } }));
  }, [id, films]);
  return films;
}
