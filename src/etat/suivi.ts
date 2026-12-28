/** Surveille les séries de Ma liste et celles que l’on regarde, pour annoncer leurs nouveaux épisodes. */
import { useEffect, useMemo } from 'react';
import { create } from 'zustand';
import { persist } from 'zustand/middleware';
import type { Serie } from '@/domaine/catalogue';
import { comparer, inedits, seriesSuivies, type Suivi } from '@/domaine/suivi';
import { useIndex } from './catalogue';
import { chargerFicheSerie } from './fiches';
import { useMaintenant } from './guide';
import { usePreferences } from './preferences';
import { reglages } from './stockage';

const useSuivis = create<{ suivis: Record<string, Suivi> }>()(persist(() => ({ suivis: {} }), { name: 'suivis', storage: reglages() }));

/** Une demande par série : on se limite aux plus récentes. */
const COMBIEN = 40;
/** Certains fournisseurs ne datent pas leurs ajouts : on regarde alors de temps en temps. */
const RELIRE = 12 * 3600_000;

let tour = 0;
async function surveiller(series: Serie[]) {
  const celui = ++tour;
  for (const s of series) {
    const avant = useSuivis.getState().suivis[s.id];
    if (avant && avant.ajout === s.ajout && Date.now() - avant.lu < RELIRE) continue;
    const { episodes, panne } = await chargerFicheSerie(s);
    if (celui !== tour) return;
    if (panne || !episodes?.length) continue;
    useSuivis.setState((e) => ({ suivis: { ...e.suivis, [s.id]: comparer(e.suivis[s.id], episodes, s.ajout, Date.now()) } }));
  }
}

export interface SerieAVoir {
  serie: Serie;
  episodes: { saison: number; numero: number }[];
}

/** Séries suivies qui ont des épisodes jamais ouverts, les dernières arrivées d’abord. */
export function useNouveauxEpisodes(): SerieAVoir[] {
  const { series } = useIndex();
  const maListe = usePreferences((e) => e.maListe);
  const avancements = usePreferences((e) => e.avancements);
  const suivis = useSuivis((e) => e.suivis);
  const maintenant = useMaintenant();
  const cles = seriesSuivies(maListe, avancements).slice(0, COMBIEN).join('\n');
  const suivies = useMemo(() => cles.split('\n').flatMap((id) => series.get(id) ?? []), [cles, series]);
  useEffect(() => {
    // Laisse l’accueil s’afficher d’abord.
    const attente = setTimeout(() => void surveiller(suivies), 1_500);
    return () => clearTimeout(attente);
  }, [suivies]);
  return suivies
    .map((serie) => ({ serie, episodes: inedits(serie.id, suivis[serie.id], avancements, maintenant) }))
    .filter((x) => x.episodes.length)
    .sort((a, b) => (suivis[b.serie.id]?.depuis ?? 0) - (suivis[a.serie.id]?.depuis ?? 0));
}

/** Épisodes jamais ouverts d’une série suivie, « saison:numéro ». */
export function useInedits(id: string): Set<string> {
  const suivi = useSuivis((e) => e.suivis[id]);
  const maintenant = useMaintenant();
  const avancements = usePreferences((e) => e.avancements);
  return new Set(inedits(id, suivi, avancements, maintenant).map((e) => `${e.saison}:${e.numero}`));
}
