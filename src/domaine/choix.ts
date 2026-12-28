/** Ce que l’appli met en avant, et dans quel ordre. */
import type { Film, Serie } from './catalogue';
import { plat } from './titres';

type Oeuvre = Film | Serie;
export type Tri = 'ajout' | 'nom' | 'annee' | 'note';

const ARTICLE = /^(?:le|la|les|l|un|une|des|the|a|an) (?=.)/;
const sansArticle = (cle: string) => cle.replace(ARTICLE, '');

const dejaTriees = new WeakMap<readonly Oeuvre[], Partial<Record<Tri, Oeuvre[]>>>();

/** Liste triée ; le résultat est gardé, car trier 40 000 titres prend un moment. */
export function trier<T extends Oeuvre>(liste: readonly T[], tri: Tri): T[] {
  let tris = dejaTriees.get(liste);
  if (!tris) dejaTriees.set(liste, (tris = {}));
  const connue = tris[tri];
  if (connue) return connue as T[];
  let triee: T[];
  if (tri === 'nom') {
    triee = liste
      .map((x) => ({ x, c: sansArticle(x.cle) }))
      .sort((a, b) => (a.c < b.c ? -1 : a.c > b.c ? 1 : 0))
      .map(({ x }) => x);
  } else {
    const valeur = tri === 'ajout' ? (x: T) => x.ajout : tri === 'annee' ? (x: T) => x.annee ?? 0 : (x: T) => x.note ?? 0;
    triee = [...liste].sort((a, b) => valeur(b) - valeur(a) || b.ajout - a.ajout);
  }
  tris[tri] = triee;
  return triee;
}

export type Une = { genre: 'film'; oeuvre: Film } | { genre: 'serie'; oeuvre: Serie };

const enSalle = (o: Oeuvre) => o.versions.length > 0 && o.versions.every((v) => v.qualite === 'CAM');

/** Cinq titres pour le haut de l’accueil : des ajouts récents, sortis récemment, avec une affiche. */
export function aLaUne(films: readonly Film[], series: readonly Serie[], annee: number): Une[] {
  const choisir = <T extends Oeuvre>(liste: readonly T[], combien: number): T[] => {
    const montrables = trier(liste, 'ajout').filter((o) => o.affiche && !enSalle(o) && !o.adulte).slice(0, 400);
    const recents = montrables.filter((o) => (o.annee ?? 0) >= annee - 1);
    return [...recents, ...montrables.filter((o) => !recents.includes(o))].slice(0, combien);
  };
  const f = choisir(films, 5).map((oeuvre): Une => ({ genre: 'film', oeuvre }));
  const s = choisir(series, 5).map((oeuvre): Une => ({ genre: 'serie', oeuvre }));
  const une = [...f.slice(0, 3), ...s.slice(0, 1), ...f.slice(3)];
  return [...une, ...s.slice(1)].slice(0, 5);
}

/** Débuts de mots qui désignent un genre, en français ou en anglais ; « Nouveautés », « 4K » ou « Netflix » n’en sont pas. */
const GENRES = /\b(?:action|aventur|adventur|animation|anime|arts martiaux|biograph|biopic|comed|crim|docu|dram|enfant|epouvante|espion|famil|fantas|guerre|histoire|histor|horr|humour|kids|manga|music|myster|noel|polar|polic|roman|science fiction|sci fi|sf\b|sport|suspense|thriller|war\b|western)/g;
const genresDe = (nom: string): string[] => plat(nom).match(GENRES) ?? [];

/** Des titres du même genre ou, quand le genre est inconnu, simplement rangés au même endroit. */
export function proches<T extends Oeuvre>(ouvert: T, liste: readonly T[], categories: readonly { id: string; nom: string }[], genresFiche: readonly string[] = [], combien = 12): { memeGenre: boolean; titres: T[] } {
  const siens = new Set([...categories.filter((k) => ouvert.categories.includes(k.id)).map((k) => k.nom), ...genresFiche].flatMap(genresDe));
  const points = new Map<string, number>();
  for (const k of categories) {
    const communs = genresDe(k.nom).filter((g) => siens.has(g)).length;
    if (communs) points.set(k.id, communs);
  }
  const memeGenre = points.size > 0;
  if (!memeGenre) for (const c of ouvert.categories) points.set(c, 1);

  const trouves: { x: T; n: number }[] = [];
  for (const x of liste) {
    if (x.id === ouvert.id || !x.affiche) continue;
    let n = 0;
    for (const c of x.categories) n += points.get(c) ?? 0;
    if (n) trouves.push({ x, n });
  }
  const titres = trouves
    .sort((a, b) => b.n - a.n || b.x.ajout - a.x.ajout)
    .slice(0, combien)
    .map(({ x }) => x);
  return { memeGenre, titres };
}

/** Une image différente pour chaque catégorie : l’affiche d’un de ses derniers ajouts. */
export function illustrer(categories: readonly { id: string }[], liste: readonly Oeuvre[]): Record<string, string> {
  const images: Record<string, string> = {};
  const prises = new Set<string>();
  const voulues = new Set(categories.map((c) => c.id));
  for (const x of trier(liste, 'ajout')) {
    if (!voulues.size) break;
    if (!x.affiche || prises.has(x.affiche)) continue;
    const c = x.categories.find((k) => voulues.has(k));
    if (!c) continue;
    images[c] = x.affiche;
    prises.add(x.affiche);
    voulues.delete(c);
  }
  return images;
}
