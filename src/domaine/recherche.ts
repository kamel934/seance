/** Recherche dans tout le catalogue, à chaque lettre tapée : une seule passe, sans index à construire. */
import type { Catalogue, Chaine, Film, Serie } from './catalogue';
import { plat } from './titres';
import type { Programme } from './xtream';

export interface Resultats {
  chaines: Chaine[];
  films: Film[];
  series: Serie[];
}

const ARTICLE = /^(?:le|la|les|l|un|une|des|the|a|an) /;

/** Plus le rang est petit, meilleure est la correspondance ; -1 : aucune. */
function rang(cle: string, requete: string, mots: string[], colle: string): number {
  if (cle.startsWith(requete)) return 0;
  if (cle.replace(ARTICLE, '').startsWith(requete)) return 1;
  const espace = ` ${cle}`;
  if (mots.every((m) => espace.includes(` ${m}`))) return 2;
  const serre = cle.replace(/ /g, '');
  if (colle.length > 3 && serre.startsWith(colle)) return 3;
  if (requete.length > 3 && (cle.includes(requete) || (mots.length > 1 && serre.includes(colle)))) return 4;
  return -1;
}

function trier<T extends { cle: string }>(liste: T[], requete: string, mots: string[], colle: string, limite: number): T[] {
  const paniers: T[][] = [[], [], [], [], []];
  for (const x of liste) {
    const r = rang(x.cle, requete, mots, colle);
    if (r >= 0) paniers[r]?.push(x);
  }
  for (const p of paniers) p.sort((a, b) => a.cle.length - b.cle.length);
  return paniers.flat().slice(0, limite);
}

export function chercher(c: Catalogue, saisie: string, limite = 300): Resultats {
  const requete = plat(saisie);
  if (!requete) return { chaines: [], films: [], series: [] };
  const mots = requete.split(' ');
  const colle = mots.join('');
  return {
    chaines: trier(c.chaines, requete, mots, colle, limite),
    films: trier(c.films, requete, mots, colle, limite),
    series: trier(c.series, requete, mots, colle, limite),
  };
}

export interface ProgrammeTrouve<C> {
  chaine: C;
  programme: Programme;
}

/** Programmes en cours ou à venir dont le titre contient tous les mots, les plus proches d’abord. */
export function chercherProgrammes<C extends { id: string }>(guide: Record<string, Programme[]>, chaines: C[], saisie: string, maintenant: number, limite = 60): ProgrammeTrouve<C>[] {
  const mots = plat(saisie).split(' ').filter(Boolean);
  if (!mots.length) return [];
  const trouves: ProgrammeTrouve<C>[] = [];
  for (const chaine of chaines)
    for (const programme of guide[chaine.id] ?? []) {
      if (programme.fin <= maintenant) continue;
      const titre = ` ${plat(programme.titre)}`;
      if (mots.every((m) => titre.includes(` ${m}`))) trouves.push({ chaine, programme });
    }
  return trouves.sort((a, b) => a.programme.debut - b.programme.debut).slice(0, limite);
}
