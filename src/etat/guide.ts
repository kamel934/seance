import type { ViewToken } from '@shopify/flash-list';
import { useEffect, useRef, useSyncExternalStore } from 'react';
import { create } from 'zustand';
import type { Chaine } from '@/domaine/catalogue';
import { chargerGuide } from '@/domaine/charger';
import { guideComplet, guideCourt, type Programme } from '@/domaine/xtream';
import { respirer, useCatalogues } from './catalogue';
import { useSources } from './sources';
import { fichiers } from './stockage';

/** Programmes par chaîne ; une liste vide veut dire « pas de guide ». */
export const useGuide = create<Record<string, Programme[]>>()(() => ({}));

const HEURE = 3600_000;
/** Un guide lu est redemandé après ce délai. */
const DUREE_DE_VIE = 3 * HEURE;
const EN_MEME_TEMPS = 4;

const lues = new Map<string, number>();
/** Demandes en attente, et la liste à l’écran d’où elles viennent. */
let file: { chaine: Chaine; liste?: string }[] = [];
let actives = 0;

// Les réponses arrivent par rafales : on les affiche par lots.
let recues: Record<string, Programme[]> = {};
let minuterie: ReturnType<typeof setTimeout> | undefined;
function recevoir(id: string, programmes: Programme[]) {
  recues[id] = programmes;
  minuterie ??= setTimeout(() => {
    minuterie = undefined;
    const lot = recues;
    recues = {};
    useGuide.setState(lot);
  }, 120);
}

function avancerFile() {
  while (actives < EN_MEME_TEMPS && file.length) {
    const chaine = file.pop()?.chaine;
    if (!chaine) return;
    actives++;
    void demander(chaine).finally(() => {
      actives--;
      avancerFile();
    });
  }
}

async function demander(chaine: Chaine) {
  const { sources } = useSources.getState();
  for (const v of chaine.versions) {
    const acces = sources.find((s) => s.id === v.source)?.acces;
    if (acces?.genre !== 'xtream' || !v.flux) continue;
    try {
      const programmes = await guideCourt(acces, v.flux);
      if (programmes.length) return recevoir(chaine.id, programmes);
    } catch {
      lues.set(chaine.id, Date.now() - DUREE_DE_VIE + 5 * 60_000); // nouvel essai dans cinq minutes
      return;
    }
    return recevoir(chaine.id, []); // les autres copies de la chaîne partagent le même guide
  }
}

/**
 * Demande le guide de ces chaînes, les dernières demandées d’abord.
 * `liste` : où elles se trouvent. Ses demandes en attente pour des chaînes que l’on n’y voit plus sont oubliées.
 */
function demanderGuide(chaines: Chaine[], liste?: string) {
  const maintenant = Date.now();
  if (liste) {
    for (const d of file) if (d.liste === liste) lues.delete(d.chaine.id);
    file = file.filter((d) => d.liste !== liste);
  }
  for (const c of [...chaines].reverse()) {
    if (maintenant - (lues.get(c.id) ?? 0) < DUREE_DE_VIE) continue;
    if (!c.versions.some((v) => v.flux) || !c.epg) continue;
    lues.set(c.id, maintenant);
    file.push({ chaine: c, liste });
  }
  avancerFile();
}

/** Un gros guide qui n’a rien donné n’est pas redemandé tout de suite. */
const PATIENCE = HEURE / 2;

/** Guides XMLTV des listes M3U : un seul gros fichier, gardé sur l’iPhone. */
async function chargerGuidesXml() {
  const { parSource } = useCatalogues.getState();
  for (const s of useSources.getState().sources) {
    const catalogue = parSource[s.id];
    if (s.acces.genre === 'xtream' || !catalogue?.guides.length || Date.now() - (lues.get(s.id) ?? 0) < 6 * HEURE) continue;
    lues.set(s.id, Date.now());
    const nom = `guide-${s.id}.json`;
    try {
      const enregistre = JSON.parse((await fichiers.lire(nom)) ?? 'null') as { date: number; guide: Record<string, Programme[]> } | null;
      if (enregistre) useGuide.setState(enregistre.guide);
      if (enregistre && Date.now() - enregistre.date < 6 * HEURE) continue;
      const guide = await chargerGuide(catalogue.guides, catalogue.chaines, { de: Date.now() - 3 * HEURE, a: Date.now() + 30 * HEURE }, { respirer });
      if (!Object.keys(guide).length) {
        lues.set(s.id, Date.now() - 6 * HEURE + PATIENCE);
        continue;
      }
      useGuide.setState(guide);
      await fichiers.ecrire(nom, JSON.stringify({ date: Date.now(), guide }));
    } catch {
      lues.set(s.id, Date.now() - 6 * HEURE + PATIENCE);
    }
  }
}
// Dès qu’un catalogue arrive, son guide suit.
useCatalogues.subscribe((e, avant) => {
  if (e.parSource !== avant.parSource) void chargerGuidesXml();
});

/** Programmes passés que le fournisseur garde encore, les plus récents d’abord. */
export async function programmesARevoir(chaine: Chaine): Promise<Programme[]> {
  const { sources } = useSources.getState();
  for (const v of chaine.versions) {
    const acces = sources.find((s) => s.id === v.source)?.acces;
    if (acces?.genre !== 'xtream' || !v.flux) continue;
    const passes = (await guideComplet(acces, v.flux)).filter((p) => p.rejeu && p.fin < Date.now());
    if (passes.length) return passes.reverse();
  }
  return [];
}

export const programmeA = (programmes: Programme[] | undefined, t: number): Programme | undefined => programmes?.find((p) => p.debut <= t && p.fin > t);

/** Programmes d’une chaîne, demandés à l’affichage puis tenus à jour. */
export function useProgrammes(chaine: Chaine | undefined): Programme[] | undefined {
  const maintenant = useMaintenant();
  useEffect(() => {
    if (chaine) demanderGuide([chaine]);
  }, [chaine, maintenant]);
  return useGuide((e) => (chaine ? e[chaine.id] : undefined));
}

/** Tient à jour le guide de ces chaînes, à l’écran ou non. */
export function useGuideDe(chaines: Chaine[], liste: string) {
  const maintenant = useMaintenant();
  useEffect(() => demanderGuide(chaines, liste), [chaines, liste, maintenant]);
}

/** Tient à jour le guide des chaînes visibles d’une liste, même quand personne n’y touche. */
export function useGuideVisible(liste: string) {
  const vues = useRef<Chaine[]>([]);
  const maintenant = useMaintenant();
  useEffect(() => {
    if (vues.current.length) demanderGuide(vues.current, liste);
  }, [maintenant, liste]);
  return ({ viewableItems }: { viewableItems: ViewToken<Chaine>[] }) => {
    vues.current = viewableItems.map((v) => v.item);
    demanderGuide(vues.current, liste);
  };
}

// ─── L’heure qu’il est ───────────────────────────────────────────────────────

const abonnes = new Set<() => void>();
let horloge: ReturnType<typeof setInterval> | undefined;
const PAS = 20_000;
let instant = Math.floor(Date.now() / PAS) * PAS;

function abonner(prevenir: () => void) {
  abonnes.add(prevenir);
  horloge ??= setInterval(() => {
    instant = Math.floor(Date.now() / PAS) * PAS;
    void chargerGuidesXml();
    abonnes.forEach((f) => f());
  }, PAS);
  return () => {
    abonnes.delete(prevenir);
    if (!abonnes.size) {
      clearInterval(horloge);
      horloge = undefined;
    }
  };
}

/** L’heure, qui avance toute seule à l’écran. */
export const useMaintenant = () => useSyncExternalStore(abonner, () => instant, () => instant);
