/**
 * Fait produire par le code TypeScript, déjà testé, les réponses que Swift doit retrouver.
 * Depuis appli/ : npx vite build --config false --ssr swift/references.ts --outDir <temp>, puis node <temp>/references.js
 */
import { readFileSync, writeFileSync } from 'node:fs';
import { creerFournisseur } from '../faux-serveur/fournisseur';
import { lireMessage, nettoyerServeur, xtreamDepuisLien } from '../src/domaine/source';
import { lireNomCategorie, lireNomChaine, lireTitre, plat } from '../src/domaine/titres';

const chaines = new Set<string>();
/** Tous les textes entre apostrophes des essais, puis tous les noms du faux fournisseur. */
for (const f of ['titres', 'source', 'catalogue', 'm3u', 'xtream'])
  for (const m of readFileSync(`tests/${f}.test.ts`, 'utf8').matchAll(/'((?:[^'\\\n]|\\.)*)'/g)) chaines.add((m[1] ?? '').replace(/\\n/g, '\n').replace(/\\(.)/g, '$1'));
const visiter = (x: unknown, fond = 0): void => {
  if (typeof x === 'string') return void (x.length < 160 && !/^(?:https?:|\/)/.test(x) && chaines.add(x));
  if (x && typeof x === 'object' && fond < 6) for (const y of x instanceof Map ? x.values() : Object.values(x)) visiter(y, fond + 1);
};
visiter(creerFournisseur(400));
const textes = [...chaines];
const ecrire = (nom: string, x: unknown) => writeFileSync(`swift/Tests/VelvoCoeurTests/References/${nom}.json`, JSON.stringify(x));
ecrire('titres', textes.map((brut) => ({ brut, plat: plat(brut), titre: lireTitre(brut), chaine: lireNomChaine(brut), categorie: lireNomCategorie(brut) })));
ecrire('sources', textes.map((brut) => ({ brut, serveur: nettoyerServeur(brut), lien: xtreamDepuisLien(brut), message: lireMessage(brut) })));
console.log(textes.length, 'textes');
