import { create } from 'zustand';
import { persist } from 'zustand/middleware';
import type { Acces, Source } from '@/domaine/source';
import { fichiers, listes, reglages, secrets } from './stockage';

export const TOUTES = 'toutes';

interface EtatSources {
  sources: Source[];
  /** Sources dont le trousseau n’a pas voulu rendre les codes cette fois-ci : gardées de côté, jamais oubliées. */
  illisibles: Omit<Source, 'acces'>[];
  /** Source affichée, ou toutes réunies. */
  active: string;
  /** Les codes ont été relus dans le trousseau. */
  pretes: boolean;
  ajouter: (source: Omit<Source, 'id'>) => Promise<Source>;
  modifier: (id: string, changements: Partial<Omit<Source, 'id'>>) => Promise<void>;
  retirer: (id: string) => Promise<void>;
  choisir: (id: string) => void;
}

const cle = (id: string) => `source.${id}`;

/** Ce qu’on garde en clair : jamais les codes, ni un lien M3U, qui les contient souvent. */
const enClair = ({ acces, ...s }: Source) => ({ ...s, genre: acces.genre });

export const useSources = create<EtatSources>()(
  persist(
    (set, get) => ({
      sources: [],
      illisibles: [],
      active: TOUTES,
      pretes: false,
      async ajouter(nouvelle) {
        const source: Source = { ...nouvelle, id: `${Date.now().toString(36)}${Math.floor(Math.random() * 1e6).toString(36)}` };
        await secrets.ecrire(cle(source.id), JSON.stringify(source.acces));
        set({ sources: [...get().sources, source], active: get().sources.length ? get().active : source.id });
        return source;
      },
      async modifier(id, changements) {
        if (changements.acces) await secrets.ecrire(cle(id), JSON.stringify(changements.acces));
        set({ sources: get().sources.map((s) => (s.id === id ? { ...s, ...changements } : s)) });
      },
      async retirer(id) {
        const acces = get().sources.find((s) => s.id === id)?.acces;
        const restantes = get().sources.filter((s) => s.id !== id);
        const active = get().active === id || restantes.length < 2 ? (restantes[0]?.id ?? TOUTES) : get().active;
        set({ sources: restantes, active });
        await secrets.effacer(cle(id));
        fichiers.effacer(`catalogue-${id}.json`);
        fichiers.effacer(`guide-${id}.json`);
        if (acces?.genre === 'fichier') await listes.effacer(acces.chemin);
      },
      choisir: (active) => set({ active }),
    }),
    {
      name: 'sources',
      storage: reglages(),
      partialize: ({ sources, illisibles, active }) => ({ sources: [...sources.map(enClair), ...illisibles], active }) as unknown as EtatSources,
    },
  ),
);

const attendre = (ms: number) => new Promise((ok) => setTimeout(ok, ms));

/** Les codes d’une source ; `undefined` s’ils n’existent plus. Lève une erreur si le trousseau refuse de répondre. */
async function lireCodes(id: string, essais = 3): Promise<Acces | undefined> {
  let texte: string | null;
  try {
    texte = await secrets.lire(cle(id));
  } catch (e) {
    if (essais <= 1) throw e;
    await attendre(300);
    return lireCodes(id, essais - 1);
  }
  try {
    return texte ? (JSON.parse(texte) as Acces) : undefined;
  } catch {
    return undefined;
  }
}

/** Rend leurs codes à ces sources, et sépare celles que le trousseau refuse d’ouvrir. */
async function ouvrir(fermees: Omit<Source, 'acces'>[]): Promise<Pick<EtatSources, 'sources' | 'illisibles'>> {
  const sources: Source[] = [];
  const illisibles: Omit<Source, 'acces'>[] = [];
  for (const s of fermees) {
    try {
      const acces = await lireCodes(s.id);
      if (acces) sources.push({ ...s, acces });
    } catch {
      illisibles.push(s);
    }
  }
  return { sources, illisibles };
}

/** Les réglages sont relus : on leur rend les codes, gardés à part dans le trousseau. */
async function relireCodes() {
  useSources.setState({ ...(await ouvrir(useSources.getState().sources)), pretes: true });
}

/** Réessaie les sources mises de côté, par exemple une fois l’iPhone déverrouillé. Rend celles qui sont revenues. */
export async function retrouverSources(): Promise<Source[]> {
  const { illisibles: fermees } = useSources.getState();
  if (!fermees.length) return [];
  const { sources, illisibles } = await ouvrir(fermees);
  const nouvelles = sources.filter((s) => !useSources.getState().sources.some((x) => x.id === s.id));
  useSources.setState((e) => ({ sources: [...e.sources, ...nouvelles], illisibles }));
  return nouvelles;
}
if (useSources.persist.hasHydrated()) void relireCodes();
else useSources.persist.onFinishHydration(() => void relireCodes());

/** « Maison » : nom proposé pour une nouvelle source. */
export function nomLibre(sources: Source[]): string {
  const noms = ['Maison', 'Vacances', 'Salon', 'Bureau'];
  return noms.find((n) => !sources.some((s) => s.nom === n)) ?? `Source ${sources.length + 1}`;
}

export const GENRES_SOURCE = { xtream: 'Xtream Codes', m3u: 'Lien M3U', fichier: 'Fichier M3U' } as const;
