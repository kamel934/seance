import { create } from 'zustand';
import { persist } from 'zustand/middleware';
import type { Tri } from '@/domaine/choix';
import { noter, type Avancements, type Repere } from '@/domaine/reprise';
import { reglages } from './stockage';

interface Preferences {
  /** « film:id » et « serie:id », du plus récent au plus ancien. */
  maListe: string[];
  /** Dans l’ordre choisi. */
  chainesFavorites: string[];
  /** Catégories épinglées ; `null` tant que l’utilisateur n’a rien choisi. */
  epinglees: string[] | null;
  /** Langues affichées ; `null` : le choix automatique. */
  langues: string[] | null;
  adultes: boolean;
  avancements: Avancements;
  /** Version choisie à la main : titre → signature. */
  versions: Record<string, string>;
  recherches: string[];
  derniereChaine?: string;
  /** Rappels programmés : programme → notification. */
  rappels: Record<string, string>;
  tri: Tri;
  /** Groupe de chaînes affiché dans Direct. */
  groupeDirect?: string;
  /** Dernières langues choisies pendant une lecture ; `langueTextes: null` : sans sous-titres. */
  langueAudio?: string;
  langueTextes?: string | null;
  basculerListe: (cle: string) => void;
  basculerFavorite: (chaine: string) => void;
  /** Met deux favorites à la place l’une de l’autre. */
  echangerFavorites: (a: string, b: string) => void;
  noter: (repere: Repere, position: number, duree: number, suivant?: Repere) => void;
  oublierReprise: (genre: 'film' | 'episode', id: string) => void;
  retenirRecherche: (texte: string) => void;
}

const basculer = (liste: string[], x: string) => (liste.includes(x) ? liste.filter((y) => y !== x) : [x, ...liste]);

export const usePreferences = create<Preferences>()(
  persist(
    (set) => ({
      maListe: [],
      chainesFavorites: [],
      epinglees: null,
      langues: null,
      adultes: false,
      avancements: {},
      versions: {},
      recherches: [],
      rappels: {},
      tri: 'ajout',
      basculerListe: (cle) => set((e) => ({ maListe: basculer(e.maListe, cle) })),
      // Une nouvelle favorite se range après les autres : l’ordre choisi ne bouge pas.
      basculerFavorite: (chaine) =>
        set((e) => ({
          chainesFavorites: e.chainesFavorites.includes(chaine) ? e.chainesFavorites.filter((c) => c !== chaine) : [...e.chainesFavorites, chaine],
          // Sans groupe choisi, la première favorite ferait changer toute la liste sous le doigt.
          groupeDirect: e.groupeDirect ?? (e.chainesFavorites.length ? 'favoris' : 'toutes'),
        })),
      echangerFavorites: (a, b) => set((e) => ({ chainesFavorites: e.chainesFavorites.map((c) => (c === a ? b : c === b ? a : c)) })),
      noter: (repere, position, duree, suivant) => set((e) => ({ avancements: noter(e.avancements, repere, position, duree, Date.now(), suivant) })),
      oublierReprise: (genre, id) => set((e) => ({ avancements: Object.fromEntries(Object.entries(e.avancements).filter(([, a]) => a.genre !== genre || a.id !== id)) })),
      retenirRecherche: (texte) => set((e) => ({ recherches: [texte, ...e.recherches.filter((r) => r.toLowerCase() !== texte.toLowerCase())].slice(0, 8) })),
    }),
    { name: 'preferences', storage: reglages() },
  ),
);
