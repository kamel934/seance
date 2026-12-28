import { AppState } from 'react-native';
import { create } from 'zustand';
import { catalogueVide, completerAvec, filtrer, fusionner, langues, type Catalogue, type Categorie, type Chaine, type Film, type Genre, type Serie } from '@/domaine/catalogue';
import { chargerSource, type Avancee } from '@/domaine/charger';
import { ErreurSource } from '@/domaine/reseau';
import type { Source } from '@/domaine/source';
import { connecter } from '@/domaine/xtream';
import { usePreferences } from './preferences';
import { retrouverSources, TOUTES, useSources } from './sources';
import { fichiers, listes } from './stockage';

/** Un catalogue plus vieux est rechargé à l’ouverture, sans attendre pour afficher l’ancien. */
const PERIME = 12 * 3600_000;
/** Une liste a manqué la dernière fois : on la redemande plus vite. */
const INCOMPLET = 10 * 60_000;
/** À changer quand la forme du catalogue enregistré change. */
const VERSION = 2;

export interface Suivi {
  phase: 'chargement' | 'pret' | 'erreur';
  avancee?: Avancee;
  erreur?: string;
}

interface EtatCatalogue {
  parSource: Record<string, Catalogue>;
  suivi: Record<string, Suivi>;
  /** Les catalogues enregistrés ont été relus. */
  ouvert: boolean;
}

export const useCatalogues = create<EtatCatalogue>()(() => ({ parSource: {}, suivi: {}, ouvert: false }));

const suivre = (id: string, suivi: Suivi) => useCatalogues.setState((e) => ({ suivi: { ...e.suivi, [id]: suivi } }));

/** Laisse l’écran se redessiner entre deux lots de calculs. */
export const respirer = () => new Promise<void>((ok) => setTimeout(ok, 0));

const enCours = new Map<string, Promise<void>>();

/** Remet à jour la date de fin et le nombre d’écrans. Une panne passagère n’arrête rien ; un refus net est expliqué. */
async function relireCompte({ id, acces }: Source) {
  if (acces.genre !== 'xtream') return;
  try {
    await useSources.getState().modifier(id, { fin: undefined, connexions: undefined, ...(await connecter(acces)) });
  } catch (e) {
    if (e instanceof ErreurSource && ['identifiants', 'expire', 'refuse'].includes(e.code)) throw e;
  }
}

/** Télécharge le catalogue d’une source et le garde sur l’iPhone. */
export function actualiser(source: Source): Promise<void> {
  const deja = enCours.get(source.id);
  if (deja) return deja;
  const travail = (async () => {
    suivre(source.id, { phase: 'chargement' });
    try {
      await relireCompte(source);
      const recu = await chargerSource(source, { respirer, lireFichier: async (chemin) => (await listes.lire(chemin)) ?? '', avancer: (avancee) => suivre(source.id, { phase: 'chargement', avancee }) });
      if (!useSources.getState().sources.some((s) => s.id === source.id)) return;
      const catalogue = completerAvec(recu, useCatalogues.getState().parSource[source.id]);
      useCatalogues.setState((e) => ({ parSource: { ...e.parSource, [source.id]: catalogue }, suivi: { ...e.suivi, [source.id]: { phase: 'pret' } } }));
      await respirer();
      await fichiers.ecrire(`catalogue-${source.id}.json`, JSON.stringify({ version: VERSION, catalogue }));
    } catch (e) {
      suivre(source.id, { phase: 'erreur', erreur: e instanceof Error ? e.message : 'Chargement impossible.' });
    } finally {
      enCours.delete(source.id);
    }
  })();
  enCours.set(source.id, travail);
  return travail;
}

/** Actualise les sources dont le catalogue manque, est ancien ou incomplet. */
function rafraichir() {
  const { parSource } = useCatalogues.getState();
  for (const s of useSources.getState().sources) {
    const c = parSource[s.id];
    if (!c || Date.now() - c.date > (c.manques ? INCOMPLET : PERIME)) void actualiser(s);
  }
}

/** Affiche ce qui est enregistré, puis rafraîchit ce qui est ancien. */
export async function ouvrirCatalogues(sources: Source[]): Promise<void> {
  const parSource: Record<string, Catalogue> = {};
  for (const s of sources) {
    try {
      const texte = await fichiers.lire(`catalogue-${s.id}.json`);
      const lu = texte ? (JSON.parse(texte) as { version: number; catalogue: Catalogue }) : undefined;
      if (lu?.version === VERSION) parSource[s.id] = lu.catalogue;
    } catch {
      // Fichier abîmé : la source sera rechargée.
    }
  }
  useCatalogues.setState((e) => ({ parSource: { ...parSource, ...e.parSource }, ouvert: true }));
  rafraichir();
}

/** Les catalogues enregistrés sont à l’écran, ou il n’y en a pas. */
export const catalogueOuvert = () =>
  new Promise<void>((ok) => {
    if (useCatalogues.getState().ouvert) return ok();
    const arreter = useCatalogues.subscribe((e) => {
      if (!e.ouvert) return;
      arreter();
      ok();
    });
  });

// iOS garde l’appli en mémoire pendant des jours : le lancement ne suffit pas pour rester à jour.
AppState.addEventListener('change', (etat) => {
  if (etat !== 'active' || !useCatalogues.getState().ouvert) return;
  void retrouverSources().then((retrouvees) => (retrouvees.length ? ouvrirCatalogues(retrouvees) : rafraichir()));
});

export function oublierCatalogue(id: string) {
  useCatalogues.setState((e) => {
    const { [id]: _retire, ...parSource } = e.parSource;
    const { [id]: _suivi, ...suivi } = e.suivi;
    return { parSource, suivi };
  });
}

// ─── Ce que l’on affiche ─────────────────────────────────────────────────────

/** Garde le dernier résultat tant que les mêmes objets reviennent. */
function memoire<A extends unknown[], R>(calcul: (...a: A) => R): (...a: A) => R {
  let derniers: A | undefined;
  let resultat: R;
  return (...a) => {
    if (!derniers || a.length !== derniers.length || a.some((x, i) => x !== derniers?.[i])) {
      resultat = calcul(...a);
      derniers = a;
    }
    return resultat;
  };
}

const VIDE = catalogueVide();
const reunir = memoire((...catalogues: Catalogue[]) => (catalogues.length ? fusionner(catalogues) : VIDE));
const proposer = memoire(langues);

/** Sans choix de l’utilisateur : le français d’abord, s’il y en a. Sinon tout. */
function langueAutomatique(c: Catalogue): string[] {
  const codes = proposer(c).map((l) => l.code);
  return codes.length > 1 && codes.includes('FR') ? ['FR'] : [];
}
const voir = memoire((c: Catalogue, choix: string[] | null, adultes: boolean) => filtrer(c, { pays: choix ?? langueAutomatique(c), adultes }));

const actives = (parSource: EtatCatalogue['parSource'], sources: Source[], active: string) => reunir(...sources.filter((s) => active === TOUTES || s.id === active).flatMap((s) => parSource[s.id] ?? []));

function useReuni(): Catalogue {
  const parSource = useCatalogues((e) => e.parSource);
  const sources = useSources((e) => e.sources);
  const active = useSources((e) => e.active);
  return actives(parSource, sources, active);
}

/** Le catalogue de la source choisie, dans les langues choisies. */
export function useCatalogue(): Catalogue {
  const reuni = useReuni();
  const choix = usePreferences((e) => e.langues);
  const adultes = usePreferences((e) => e.adultes);
  return voir(reuni, choix, adultes);
}

/** Le même, en dehors d’un écran. */
export function catalogueActuel(): Catalogue {
  const { sources, active } = useSources.getState();
  const { langues, adultes } = usePreferences.getState();
  return voir(actives(useCatalogues.getState().parSource, sources, active), langues, adultes);
}

/** Chaque source a donné son catalogue, ou dit qu’elle ne le pouvait pas. */
export function useToutCharge(): boolean {
  const sources = useSources((e) => e.sources);
  return useCatalogues((e) => sources.every((s) => e.parSource[s.id] || e.suivi[s.id]?.phase === 'erreur'));
}

export function useLangues() {
  const reuni = useReuni();
  const choix = usePreferences((e) => e.langues);
  const proposees = proposer(reuni);
  const choisies = choix ?? langueAutomatique(reuni);
  // Un choix sans rapport avec cette source ne filtre rien : l’écran doit dire « Toutes ».
  return { proposees, choisies: proposees.some((l) => choisies.includes(l.code)) ? choisies : [] };
}

export interface Index {
  chaines: Map<string, Chaine>;
  films: Map<string, Film>;
  series: Map<string, Serie>;
  categories: Map<string, Categorie>;
}
const index = new WeakMap<Catalogue, Index>();

export function indexer(c: Catalogue): Index {
  let i = index.get(c);
  if (!i) {
    const parId = <T extends { id: string }>(l: T[]) => new Map(l.map((x) => [x.id, x]));
    i = { chaines: parId(c.chaines), films: parId(c.films), series: parId(c.series), categories: parId(c.categories) };
    index.set(c, i);
  }
  return i;
}

export const useIndex = (): Index => indexer(useCatalogue());

/** Catégories d’un genre, les plus fournies d’abord. */
const parGenre = new WeakMap<Categorie[], Partial<Record<Genre, Categorie[]>>>();
export function categoriesDe(c: Catalogue, genre: Genre): Categorie[] {
  let l = parGenre.get(c.categories);
  if (!l) parGenre.set(c.categories, (l = {}));
  return (l[genre] ??= c.categories.filter((k) => k.genre === genre).sort((a, b) => b.nombre - a.nombre));
}
