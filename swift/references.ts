/**
 * Fait produire par le code TypeScript, déjà testé, les réponses que Swift doit retrouver.
 * Depuis appli/ : npx vite build --ssr swift/references.ts --outDir node_modules/.cache/ref, puis node node_modules/.cache/ref/references.mjs
 */
import { readFileSync, writeFileSync } from 'node:fs';
import { creerFournisseur } from '../faux-serveur/fournisseur';
import { type Catalogue, type Version } from '../src/domaine/catalogue';
import { demarrer } from '../faux-serveur/serveur';
import { chargerSource } from '../src/domaine/charger';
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

const v = (l: Version[]) => l.map((x) => [x.flux, x.ext, x.qualite, x.langue, x.pays].map((y) => y ?? '').join('/')).join(',');
const resumer = (c: Catalogue) => {
  const o = (x: Catalogue['series'][number]) => `${x.id} | ${x.titre} | ${x.annee ?? 0} | ${!!x.adulte} | ${x.categories.join(',')} | ${v(x.versions)} | ${x.episodes?.length ?? 0}`;
  return {
    chaines: c.chaines.map((x) => `${x.id} | ${x.nom} | ${x.numero} | ${x.epg ?? ''} | ${x.rejeu ?? 0} | ${!!x.adulte} | ${x.categories.join(',')} | ${v(x.versions)}`),
    films: c.films.map(o),
    series: c.series.map(o),
    categories: c.categories.map((k) => `${k.id} | ${k.nom} | ${k.nombre} | ${k.reunies} | ${k.adulte}`),
  };
};
const s = await demarrer({ volume: 400 });
ecrire('xtream', resumer(await chargerSource({ id: 'maison', nom: 'Maison', acces: { genre: 'xtream', serveur: s.url, utilisateur: 'demo', motDePasse: 'secret' } })));
ecrire('m3u', resumer(await chargerSource({ id: 'maison', nom: 'Maison', acces: { genre: 'm3u', lien: `${s.url}/liste.m3u` } })));
await s.arreter();
process.exit(0); // le faux serveur, embarqué, se croit lancé directement et garderait le programme ouvert
