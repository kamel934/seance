/**
 * Le catalogue : ce que l’appli affiche, une fois les listes brutes des fournisseurs nettoyées.
 * Chaque titre n’y figure qu’une fois ; ses différentes copies (4K, HD, VOST…) sont ses versions.
 */
import { nomPays } from './pays';
import { cleChaine, lireNomCategorie, lireNomChaine, lireTitre, plat, type CategorieLue, type Langue, type Qualite } from './titres';

export type Genre = 'direct' | 'films' | 'series';

/** Une copie lisible d’un contenu. */
export interface Version {
  source: string;
  /** Numéro du flux chez un fournisseur Xtream. */
  flux?: string;
  /** Adresse complète, pour une liste M3U. */
  adresse?: string;
  /** Extension du fichier : mp4, mkv, m3u8… */
  ext?: string;
  entetes?: Record<string, string>;
  qualite?: Qualite;
  langue?: Langue;
  pays?: string;
  hdr?: boolean;
  hevc?: boolean;
}

interface Contenu {
  id: string;
  categories: string[];
  versions: Version[];
  /** Texte aplati pour la recherche. */
  cle: string;
  adulte?: boolean;
}

export interface Chaine extends Contenu {
  nom: string;
  numero: number;
  logo?: string;
  /** Identifiant de la chaîne dans le guide TV. */
  epg?: string;
  /** Nombre de jours de rattrapage gardés par le fournisseur. */
  rejeu?: number;
}

interface Oeuvre extends Contenu {
  titre: string;
  annee?: number;
  affiche?: string;
  note?: number;
  /** Date d’ajout par le fournisseur, en millisecondes. */
  ajout: number;
  /** Identifiant chez TMDB, quand le fournisseur le donne. */
  tmdb?: string;
}

export type Film = Oeuvre;

export interface EpisodeListe {
  saison: number;
  numero: number;
  titre?: string;
  image?: string;
  version: Version;
}

export interface Serie extends Oeuvre {
  fond?: string;
  resume?: string;
  genres?: string[];
  /** Épisodes déjà connus : seules les listes M3U les donnent d’avance. */
  episodes?: EpisodeListe[];
}

export interface Categorie {
  id: string;
  genre: Genre;
  nom: string;
  pays?: string;
  adulte: boolean;
  nombre: number;
  /** Nombre de listes du fournisseur réunies ici (« Action HD », « ACTION 4K »…). */
  reunies: number;
}

export interface Catalogue {
  chaines: Chaine[];
  films: Film[];
  series: Serie[];
  categories: Categorie[];
  /** Adresses de guides TV (XMLTV) annoncées par la source. */
  guides: string[];
  date: number;
  /** Listes que le serveur n’a pas données la dernière fois : à redemander bientôt. */
  manques?: Genre[];
}

// ─── Listes brutes ───────────────────────────────────────────────────────────

type Acces = Pick<Version, 'flux' | 'adresse' | 'ext' | 'entetes'>;

export interface OeuvreBrute {
  nom: string;
  annee?: number;
  affiche?: string;
  note?: number;
  ajout?: number;
  categories: string[];
  tmdb?: string;
  adulte?: boolean;
  acces: Acces;
}
export interface SerieBrute extends OeuvreBrute {
  fond?: string;
  resume?: string;
  genres?: string[];
  episodes?: (Omit<EpisodeListe, 'version'> & { acces: Acces })[];
}
export interface ChaineBrute {
  nom: string;
  numero?: number;
  logo?: string;
  epg?: string;
  rejeu?: number;
  categories: string[];
  adulte?: boolean;
  acces: Acces;
}
export interface Brut {
  categories: { genre: Genre; cle: string; nom: string }[];
  chaines: ChaineBrute[];
  films: OeuvreBrute[];
  series: SerieBrute[];
  guides: string[];
  /** Listes que le serveur n’a pas pu donner. */
  manques?: Genre[];
}

export const brutVide = (): Brut => ({ categories: [], chaines: [], films: [], series: [], guides: [] });
export const catalogueVide = (): Catalogue => ({ chaines: [], films: [], series: [], categories: [], guides: [], date: 0 });

// ─── Construction ────────────────────────────────────────────────────────────

/** Rend la main à l’écran pendant les longs calculs. */
export type Respirer = () => Promise<void>;
const LOT = 400;

const RANG_LANGUE: Record<string, number> = { VF: 0, MULTI: 1, '': 2, VOST: 3, VO: 4 };
const RANG_QUALITE: Record<string, number> = { '4K': 0, FHD: 1, HD: 2, '': 3, SD: 4, CAM: 5 };

/** La version proposée d’abord : en français, puis dans la meilleure image. */
export function comparerVersions(a: Version, b: Version): number {
  const francais = (v: Version) => (v.pays && !['FR', 'BE', 'CH', 'CA', 'AFR'].includes(v.pays) ? 2 : 0);
  return (
    (RANG_LANGUE[a.langue ?? ''] ?? 2) + francais(a) - (RANG_LANGUE[b.langue ?? ''] ?? 2) - francais(b) ||
    (RANG_QUALITE[a.qualite ?? ''] ?? 3) - (RANG_QUALITE[b.qualite ?? ''] ?? 3) ||
    Number(b.hdr ?? false) - Number(a.hdr ?? false)
  );
}

interface Rangement {
  /** Clé brute du fournisseur → catégorie nettoyée. */
  parCle: Map<string, { categorie: Categorie; lue: CategorieLue }>;
  liste: Categorie[];
}

function rangerCategories(brut: Brut): Rangement {
  const parCle: Rangement['parCle'] = new Map();
  const parId = new Map<string, Categorie>();
  for (const c of brut.categories) {
    const lue = lireNomCategorie(c.nom);
    const id = `${c.genre}:${lue.cle}`;
    let categorie = parId.get(id);
    if (categorie) categorie.reunies++;
    else {
      categorie = { id, genre: c.genre, nom: lue.nom, pays: lue.pays, adulte: lue.adulte, nombre: 0, reunies: 1 };
      parId.set(id, categorie);
    }
    parCle.set(`${c.genre}:${c.cle}`, { categorie, lue });
  }
  return { parCle, liste: [...parId.values()] };
}

/** Catégories d’un contenu, et ce qu’elles disent de lui quand son nom ne le dit pas (langue, qualité, pays). */
function situer(genre: Genre, cles: string[], rangement: Rangement) {
  const ids: string[] = [];
  let adulte = cles.length > 0;
  const indices: Pick<Version, 'qualite' | 'langue' | 'pays'> = {};
  for (const cle of cles) {
    const r = rangement.parCle.get(`${genre}:${cle}`);
    if (!r) continue;
    if (!ids.includes(r.categorie.id)) ids.push(r.categorie.id);
    if (!r.lue.adulte) adulte = false;
    indices.qualite ??= r.lue.qualite;
    indices.langue ??= r.lue.langue;
    indices.pays ??= r.lue.pays;
  }
  return { ids, adulte: adulte && ids.length > 0, indices };
}

const memeCopie = (a: Version, b: Version) => a.source === b.source && a.flux === b.flux && a.adresse === b.adresse;

function ajouterVersion(contenu: Contenu, version: Version, categories: string[]) {
  if (!contenu.versions.some((v) => memeCopie(v, version))) contenu.versions.push(version);
  for (const c of categories) if (!contenu.categories.includes(c)) contenu.categories.push(c);
}

/** Réunit films ou séries par titre et année, ou par fiche TMDB quand le fournisseur la donne. */
class Reunion<T extends Oeuvre> {
  private readonly parCle = new Map<string, T>();
  private readonly parTmdb = new Map<string, T>();
  private readonly parTitre = new Map<string, Set<T>>();
  private readonly pris = new Set<string>();
  readonly liste: T[] = [];

  trouver(cle: string, annee: number | undefined, tmdb: string | undefined): T | undefined {
    const parFiche = tmdb ? this.parTmdb.get(tmdb) : undefined;
    if (parFiche) return parFiche;
    const meme = this.parCle.get(`${cle}|${annee ?? ''}`);
    const autreFiche = meme?.tmdb;
    return tmdb && autreFiche && autreFiche !== tmdb ? undefined : meme;
  }

  inscrire(oeuvre: T, cle: string, annee: number | undefined, tmdb: string | undefined) {
    // Deux œuvres peuvent porter le même nom la même année.
    const base = oeuvre.id;
    if (this.pris.has(base) && tmdb) oeuvre.id = `${base}-tmdb${tmdb}`;
    for (let n = 2; this.pris.has(oeuvre.id); n++) oeuvre.id = `${base}-${n}`;
    this.pris.add(oeuvre.id);
    this.liste.push(oeuvre);
    this.relier(oeuvre, cle, annee, tmdb);
  }

  relier(oeuvre: T, cle: string, annee: number | undefined, tmdb: string | undefined) {
    const k = `${cle}|${annee ?? ''}`;
    if (!this.parCle.has(k)) this.parCle.set(k, oeuvre);
    const memes = this.parTitre.get(cle);
    if (memes) memes.add(oeuvre);
    else this.parTitre.set(cle, new Set([oeuvre]));
    if (tmdb && !oeuvre.tmdb) {
      oeuvre.tmdb = tmdb;
      this.parTmdb.set(tmdb, oeuvre);
    }
  }

  /** « Titanic » sans année rejoint « Titanic (1997) » quand il n’y a qu’un seul Titanic daté. */
  rapprocherSansAnnee(fondre: (dans: T, depuis: T) => void): T[] {
    const absorbes = new Set<T>();
    for (const memes of this.parTitre.values()) {
      if (memes.size !== 2) continue;
      const [a, b] = [...memes] as [T, T];
      const [date, sans] = a.annee ? [a, b] : [b, a];
      if (!date.annee || sans.annee || absorbes.has(date) || absorbes.has(sans)) continue;
      fondre(date, sans);
      absorbes.add(sans);
    }
    return absorbes.size ? this.liste.filter((o) => !absorbes.has(o)) : this.liste;
  }
}

const identifiant = (cle: string, annee?: number) => cle.replace(/ /g, '-') + (annee ? `-${annee}` : '');

function completer(o: Oeuvre, b: OeuvreBrute) {
  o.affiche ??= b.affiche;
  o.note ??= b.note;
  if (b.ajout && b.ajout > o.ajout) o.ajout = b.ajout;
}

export async function construireCatalogue(brut: Brut, source: string, respirer?: Respirer): Promise<Catalogue> {
  const rangement = rangerCategories(brut);
  let n = 0;
  const souffler = async () => {
    if (++n % LOT === 0) await respirer?.();
  };

  const parId = new Map<string, Chaine>();
  let rang = 0;
  for (const b of brut.chaines) {
    await souffler();
    const lue = lireNomChaine(b.nom);
    if (lue.separateur) continue;
    const { ids, adulte, indices } = situer('direct', b.categories, rangement);
    const pays = lue.pays ?? indices.pays;
    const version: Version = { source, ...b.acces, qualite: lue.qualite ?? indices.qualite, langue: lue.langue, pays, hdr: lue.hdr, hevc: lue.hevc };
    const id = cleChaine(lue.nom, pays);
    let c = parId.get(id);
    if (!c) {
      c = { id, nom: lue.nom, numero: ++rang, categories: [], versions: [], cle: plat(lue.nom), adulte: b.adulte || adulte || undefined };
      parId.set(id, c);
    }
    c.logo ??= b.logo;
    c.epg ??= b.epg;
    if (b.rejeu) c.rejeu = Math.max(c.rejeu ?? 0, b.rejeu);
    ajouterVersion(c, version, ids);
  }

  const films = new Reunion<Film>();
  for (const b of brut.films) {
    await souffler();
    const lu = lireTitre(b.nom);
    const annee = lu.annee ?? b.annee;
    const { ids, adulte, indices } = situer('films', b.categories, rangement);
    let f = films.trouver(lu.cle, annee, b.tmdb);
    if (f) films.relier(f, lu.cle, annee, b.tmdb);
    else {
      f = { id: identifiant(lu.cle, annee), titre: lu.titre, annee, ajout: 0, categories: [], versions: [], cle: lu.cle, adulte: b.adulte || adulte || undefined };
      films.inscrire(f, lu.cle, annee, b.tmdb);
    }
    completer(f, b);
    ajouterVersion(f, { source, ...b.acces, qualite: lu.qualite ?? indices.qualite, langue: lu.langue ?? indices.langue, pays: lu.pays ?? indices.pays, hdr: lu.hdr, hevc: lu.hevc }, ids);
  }

  const series = new Reunion<Serie>();
  for (const b of brut.series) {
    await souffler();
    const lu = lireTitre(b.nom);
    const annee = lu.annee ?? b.annee;
    const { ids, adulte, indices } = situer('series', b.categories, rangement);
    let s = series.trouver(lu.cle, annee, b.tmdb);
    if (s) series.relier(s, lu.cle, annee, b.tmdb);
    else {
      s = { id: identifiant(lu.cle, annee), titre: lu.titre, annee, ajout: 0, categories: [], versions: [], cle: lu.cle, adulte: b.adulte || adulte || undefined };
      series.inscrire(s, lu.cle, annee, b.tmdb);
    }
    completer(s, b);
    s.fond ??= b.fond;
    s.resume ??= b.resume;
    s.genres ??= b.genres;
    const commun = { qualite: lu.qualite ?? indices.qualite, langue: lu.langue ?? indices.langue, pays: lu.pays ?? indices.pays, hdr: lu.hdr, hevc: lu.hevc };
    if (b.episodes) {
      s.episodes ??= [];
      for (const { acces, ...e } of b.episodes) s.episodes.push({ ...e, version: { source, ...commun, ...acces } });
      for (const c of ids) if (!s.categories.includes(c)) s.categories.push(c);
    } else ajouterVersion(s, { source, ...b.acces, ...commun }, ids);
  }

  const catalogue: Catalogue = {
    chaines: [...parId.values()],
    films: films.rapprocherSansAnnee(fondreOeuvre),
    series: series.rapprocherSansAnnee(fondreSerie),
    categories: rangement.liste,
    guides: brut.guides,
    date: Date.now(),
    ...(brut.manques?.length ? { manques: brut.manques } : {}),
  };
  return finir(catalogue);
}

const LISTES = { direct: 'chaines', films: 'films', series: 'series' } as const satisfies Record<Genre, keyof Catalogue>;

/** Après une actualisation incomplète, reprend de l’ancien catalogue les listes qui ne sont pas arrivées. */
export function completerAvec(nouveau: Catalogue, ancien: Catalogue | undefined): Catalogue {
  if (!ancien || !nouveau.manques?.length) return nouveau;
  const c = { ...nouveau };
  for (const genre of nouveau.manques) {
    const liste = LISTES[genre];
    const rangees = ancien.categories.filter((k) => k.genre === genre);
    // Seules les catégories ont manqué, et on n’en avait pas : la nouvelle liste vaut mieux.
    if (!ancien[liste].length || (nouveau[liste].length && !rangees.length)) continue;
    Object.assign(c, { [liste]: ancien[liste] });
    c.categories = [...c.categories.filter((k) => k.genre !== genre), ...rangees];
  }
  return c;
}

function fondreOeuvre(dans: Oeuvre, depuis: Oeuvre) {
  for (const v of depuis.versions) ajouterVersion(dans, v, depuis.categories);
  for (const c of depuis.categories) if (!dans.categories.includes(c)) dans.categories.push(c);
  dans.affiche ??= depuis.affiche;
  dans.note ??= depuis.note;
  dans.ajout = Math.max(dans.ajout, depuis.ajout);
  dans.tmdb ??= depuis.tmdb;
}

function fondreSerie(dans: Serie, depuis: Serie) {
  fondreOeuvre(dans, depuis);
  dans.fond ??= depuis.fond;
  dans.resume ??= depuis.resume;
  dans.genres ??= depuis.genres;
  if (depuis.episodes) dans.episodes = [...(dans.episodes ?? []), ...depuis.episodes];
}

/** Trie les versions et compte les contenus de chaque catégorie ; les catégories vides disparaissent. */
function finir(c: Catalogue): Catalogue {
  const nombres = new Map<string, number>();
  for (const liste of [c.chaines, c.films, c.series])
    for (const contenu of liste) {
      if (contenu.versions.length > 1) contenu.versions.sort(comparerVersions);
      for (const id of contenu.categories) nombres.set(id, (nombres.get(id) ?? 0) + 1);
    }
  c.categories = c.categories.filter((k) => (k.nombre = nombres.get(k.id) ?? 0) > 0);
  return c;
}

/** Réunit plusieurs sources en un seul catalogue : un titre présent partout n’apparaît qu’une fois. */
export function fusionner(catalogues: Catalogue[]): Catalogue {
  if (catalogues.length === 1) return catalogues[0] as Catalogue;
  const categories = new Map<string, Categorie>();
  const guides = new Set<string>();
  const parId = <T extends Contenu>(listes: T[][], fondre: (dans: T, depuis: T) => void): T[] => {
    const vus = new Map<string, T>();
    for (const liste of listes)
      for (const x of liste) {
        const deja = vus.get(x.id);
        if (deja) fondre(deja, x);
        else vus.set(x.id, { ...x, categories: [...x.categories], versions: [...x.versions] });
      }
    return [...vus.values()];
  };
  for (const c of catalogues) {
    c.guides.forEach((g) => guides.add(g));
    for (const k of c.categories) {
      const deja = categories.get(k.id);
      if (deja) deja.reunies += k.reunies;
      else categories.set(k.id, { ...k });
    }
  }
  const chaines = parId(catalogues.map((c) => c.chaines), (dans, depuis) => {
    for (const v of depuis.versions) ajouterVersion(dans, v, depuis.categories);
    dans.logo ??= depuis.logo;
    dans.epg ??= depuis.epg;
    dans.rejeu ??= depuis.rejeu;
  });
  chaines.forEach((c, i) => (c.numero = i + 1));
  return finir({
    chaines,
    films: parId(catalogues.map((c) => c.films), fondreOeuvre),
    series: parId(catalogues.map((c) => c.series), fondreSerie),
    categories: [...categories.values()],
    guides: [...guides],
    date: Math.min(...catalogues.map((c) => c.date)),
  });
}

// ─── Ce que l’utilisateur choisit de voir ────────────────────────────────────

export interface Filtre {
  /** Codes de langue ou de pays affichés ; vide : tout. */
  pays: string[];
  adultes: boolean;
}

export interface LangueProposee {
  code: string;
  nom: string;
  nombre: number;
}

/** Langues et pays présents, du plus fourni au moins fourni. */
export function langues(c: Catalogue): LangueProposee[] {
  const nombres = new Map<string, number>();
  for (const k of c.categories) if (k.pays && !k.adulte) nombres.set(k.pays, (nombres.get(k.pays) ?? 0) + k.nombre);
  return [...nombres].map(([code, nombre]) => ({ code, nom: nomPays(code), nombre })).sort((a, b) => b.nombre - a.nombre);
}

/** Ne garde que les langues choisies. Ce dont on ignore la langue reste visible : rien ne disparaît sans raison. */
export function filtrer(c: Catalogue, { pays, adultes }: Filtre): Catalogue {
  // Un choix fait pour une autre source, sans rien qui y réponde ici, masquerait tout.
  const connus = pays.some((p) => c.categories.some((k) => k.pays === p && !k.adulte));
  if (!connus && adultes) return c;
  const choisis = new Set(connus ? pays : []);
  const visibles = new Set<string>();
  const categories = c.categories.filter((k) => {
    const oui = (adultes || !k.adulte) && (!choisis.size || !k.pays || choisis.has(k.pays));
    if (oui) visibles.add(k.id);
    return oui;
  });
  const garder = <T extends Contenu>(liste: T[]) =>
    liste.filter((x) => (adultes || !x.adulte) && (x.categories.length ? x.categories.some((k) => visibles.has(k)) : !choisis.size || x.versions.some((v) => !v.pays || choisis.has(v.pays))));
  return { ...c, categories, chaines: garder(c.chaines), films: garder(c.films), series: garder(c.series) };
}

const QUALITES: Record<Qualite, string> = { '4K': '4K', FHD: 'Full HD', HD: 'HD', SD: 'SD', CAM: 'Filmé en salle' };
const LANGUES: Record<Langue, string> = { VF: 'Français', VOST: 'Version originale sous-titrée', VO: 'Version originale', MULTI: 'Plusieurs langues' };

/** Ce qui distingue une version pour l’utilisateur, à retenir d’une visite à l’autre. Jamais l’adresse : elle contient souvent ses codes. */
export const signature = (v: Version): string => [v.source, v.langue, v.pays, v.qualite, v.hdr ? 'HDR' : '', v.ext].join('|');
const sansFormat = (s: string) => s.slice(0, s.lastIndexOf('|'));

/** La version choisie lors d’une visite précédente ou, à défaut, la même dans un autre format. */
export function retrouverVersion(versions: readonly Version[], choix: string | undefined): Version | undefined {
  if (!choix) return undefined;
  return versions.find((v) => signature(v) === choix) ?? versions.find((v) => sansFormat(signature(v)) === sansFormat(choix));
}

/** Les versions qui se distinguent vraiment : deux copies identiques n’en font qu’une. */
export function distinctes(versions: readonly Version[]): Version[] {
  const vues = new Set<string>();
  return versions.filter((v) => !vues.has(signature(v)) && vues.add(signature(v)));
}

/** « 4K HDR » et « Français » : les deux lignes d’une version. */
export function decrireVersion(v: Version): { image: string; langue: string } {
  const image = v.qualite ? QUALITES[v.qualite] + (v.hdr && v.qualite !== 'CAM' ? ' HDR' : '') : 'Qualité standard';
  return { image, langue: v.langue ? LANGUES[v.langue] : v.pays ? nomPays(v.pays) : '' };
}

/** Petites étiquettes d’une fiche : « 4K », « VF »… */
export function etiquettes(versions: Version[]): string[] {
  const q = versions.map((v) => v.qualite).filter((x): x is Qualite => !!x);
  const meilleure = (['4K', 'FHD', 'HD', 'SD', 'CAM'] as const).find((x) => q.includes(x));
  const l = new Set(versions.map((v) => v.langue ?? (v.pays === 'FR' ? 'VF' : undefined)));
  return [meilleure === 'FHD' ? 'HD' : meilleure === 'CAM' ? 'Salle' : meilleure, ...(['VF', 'MULTI', 'VOST', 'VO'] as const).filter((x) => l.has(x)).slice(0, 2)].filter((x): x is string => !!x);
}
