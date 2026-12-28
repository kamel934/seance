import { describe, expect, it } from 'vitest';
import { brutVide, completerAvec, construireCatalogue, filtrer, type Brut } from '@/domaine/catalogue';

const brut = (b: Partial<Brut>): Brut => ({ ...brutVide(), ...b });
const film = (nom: string, flux: string, plus: object = {}) => ({ nom, categories: ['1'], acces: { flux }, ...plus });
const CATEGORIES: Brut['categories'] = [
  { genre: 'direct', cle: '1', nom: 'EN | News' },
  { genre: 'films', cle: '1', nom: 'EN | Action' },
];

describe('Un titre, un identifiant', () => {
  it('distingue deux films de même titre et de même année que TMDB sépare', async () => {
    const c = await construireCatalogue(brut({ films: [film('Titre A (2020)', '1', { tmdb: '1' }), film('Titre A (2020)', '2', { tmdb: '2' })] }), 's');
    expect(c.films.map((f) => f.versions.map((v) => v.flux))).toEqual([['1'], ['2']]);
    expect(new Set(c.films.map((f) => f.id)).size).toBe(2);
  });

  it('fait de même pour les séries', async () => {
    const c = await construireCatalogue(brut({ series: [film('Titre A (2020)', '1', { tmdb: '1' }), film('Titre A (2020)', '2', { tmdb: '2' })] }), 's');
    expect(new Set(c.series.map((f) => f.id)).size).toBe(2);
  });
});

describe('Une actualisation incomplète', () => {
  const complet = () => construireCatalogue(brut({ categories: CATEGORIES, chaines: [film('Une', '10')], films: [film('Titanic (1997)', '1')] }), 's');

  it('garde les films d’avant quand leur liste n’est pas arrivée', async () => {
    const nouveau = await construireCatalogue(brut({ categories: CATEGORIES.slice(0, 1), chaines: [film('Deux', '11')], manques: ['films'] }), 's');
    const c = completerAvec(nouveau, await complet());
    expect([c.chaines.map((x) => x.nom), c.films.map((x) => x.titre)]).toEqual([['Deux'], ['Titanic']]);
    expect(c.categories.map((k) => [k.genre, k.nombre])).toEqual([['direct', 1], ['films', 1]]);
    expect(c.manques).toEqual(['films']);
  });

  it('accepte qu’une liste bien reçue soit vide', async () => {
    const nouveau = await construireCatalogue(brut({ chaines: [film('Deux', '11')] }), 's');
    expect(completerAvec(nouveau, await complet()).films).toEqual([]);
  });

  it('garde ce qui est arrivé quand il n’y avait rien avant', async () => {
    const nouveau = await construireCatalogue(brut({ chaines: [film('Deux', '11')], manques: ['films'] }), 's');
    expect(completerAvec(nouveau, undefined).chaines).toHaveLength(1);
  });
});

describe('Choisir ses langues', () => {
  it('ignore un choix qui ne correspond à rien dans cette source, plutôt que de tout masquer', async () => {
    const c = await construireCatalogue(brut({ categories: CATEGORIES, films: [film('Titanic (1997)', '1')] }), 's');
    expect(filtrer(c, { pays: ['FR'], adultes: false }).films).toHaveLength(1);
  });

  it('masque toujours les langues non choisies quand le choix existe', async () => {
    const categories: Brut['categories'] = [...CATEGORIES, { genre: 'films', cle: '2', nom: 'FR | Action' }];
    const c = await construireCatalogue(brut({ categories, films: [film('Titanic (1997)', '1'), film('Amélie (2001)', '2', { categories: ['2'] })] }), 's');
    expect(filtrer(c, { pays: ['FR'], adultes: false }).films.map((f) => f.titre)).toEqual(['Amélie']);
  });
});
