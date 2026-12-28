import { describe, expect, it } from 'vitest';
import type { Film, Serie } from '@/domaine/catalogue';
import { aLaUne, illustrer, proches, trier } from '@/domaine/choix';

const JOUR = 86_400_000;
const film = (id: string, p: Partial<Film> = {}): Film => ({ id, titre: id, cle: id, ajout: 0, annee: 2026, affiche: `http://images.test/${id}.jpg`, categories: [], versions: [{ source: 's' }], ...p });
const serie = (id: string, p: Partial<Serie> = {}): Serie => film(id, p);

describe('Mettre des titres à la une', () => {
  const films = ['a', 'b', 'c', 'd', 'e', 'f'].map((id, i) => film(id, { ajout: (10 - i) * JOUR }));

  it('mélange quatre films et une série parmi les derniers ajouts', () => {
    const une = aLaUne(films, [serie('s1', { ajout: 9 * JOUR }), serie('s2', { ajout: JOUR })], 2026);
    expect(une.map((x) => [x.genre, x.oeuvre.id])).toEqual([['film', 'a'], ['film', 'b'], ['film', 'c'], ['serie', 's1'], ['film', 'd']]);
  });

  it('écarte les titres sans affiche, les copies filmées en salle et les vieux films rajoutés', () => {
    const une = aLaUne([film('nu', { ajout: 99 * JOUR, affiche: undefined }), film('salle', { ajout: 98 * JOUR, versions: [{ source: 's', qualite: 'CAM' }] }), film('vieux', { ajout: 97 * JOUR, annee: 1974 }), ...films], [], 2026);
    expect(une.map((x) => x.oeuvre.id)).toEqual(['a', 'b', 'c', 'd', 'e']);
  });

  it('se contente de vieux titres quand il n’y a rien de récent', () => {
    expect(aLaUne([film('vieux', { annee: 1974 })], [], 2026).map((x) => x.oeuvre.id)).toEqual(['vieux']);
    expect(aLaUne([], [], 2026)).toEqual([]);
  });
});

describe('Trier une grille', () => {
  const l = [film('la-zone', { titre: 'La Zone', cle: 'la zone', annee: 1999, note: 7, ajout: 3 }), film('avatar', { titre: 'Avatar', cle: 'avatar', annee: 2009, ajout: 1 }), film('le-bal', { titre: 'Le Bal', cle: 'le bal', annee: 2020, note: 8.5, ajout: 2 })];
  it.each([
    ['ajout', ['la-zone', 'le-bal', 'avatar']],
    ['nom', ['avatar', 'le-bal', 'la-zone']], // l’article ne compte pas
    ['annee', ['le-bal', 'avatar', 'la-zone']],
    ['note', ['le-bal', 'la-zone', 'avatar']],
  ] as const)('par %s', (tri, attendu) => {
    expect(trier(l, tri).map((x) => x.id)).toEqual(attendu);
    expect(l[0]?.id).toBe('la-zone'); // la liste d’origine ne bouge pas
  });
});

describe('Proposer des titres proches', () => {
  const categories = [
    { id: 'thriller', nom: 'Thriller' },
    { id: 'comedie', nom: 'Comédie' },
    { id: 'famille', nom: 'Famille' },
    { id: 'neuf', nom: 'Nouveautés' },
    { id: '4k', nom: 'Films 4K' },
  ];
  const ids = (x: { titres: Film[] }) => x.titres.map((t) => t.id);

  it('place d’abord ceux qui partagent le plus de genres, sans le titre ouvert', () => {
    const ouvert = film('x', { categories: ['comedie', 'famille'] });
    const l = [film('rien', { categories: ['thriller'] }), film('un', { categories: ['comedie'], ajout: 9 }), film('deux', { categories: ['comedie', 'famille'], ajout: 1 }), ouvert];
    expect(proches(ouvert, l, categories)).toMatchObject({ memeGenre: true, titres: [{ id: 'deux' }, { id: 'un' }] });
  });

  it('ne rapproche pas deux films seulement parce qu’ils sont nouveaux ou en 4K', () => {
    const ouvert = film('x', { categories: ['thriller', 'neuf', '4k'] });
    const l = [film('dessin-anime', { categories: ['famille', 'neuf', '4k'], ajout: 9 }), film('polar', { categories: ['thriller'], ajout: 1 })];
    expect(ids(proches(ouvert, l, categories))).toEqual(['polar']);
  });

  it('se sert des genres de la fiche pour un film rangé seulement dans les nouveautés', () => {
    const ouvert = film('x', { categories: ['neuf'] });
    const l = [film('autre-nouveaute', { categories: ['neuf'], ajout: 9 }), film('drole', { categories: ['comedie'], ajout: 1 })];
    expect(ids(proches(ouvert, l, categories, ['Comédie dramatique']))).toEqual(['drole']);
  });

  it('sans aucun genre connu, propose la même catégorie et ne parle pas de genre', () => {
    const ouvert = film('x', { categories: ['neuf'] });
    expect(proches(ouvert, [film('autre', { categories: ['neuf'] }), film('loin', { categories: ['comedie'] })], categories)).toMatchObject({ memeGenre: false, titres: [{ id: 'autre' }] });
  });
});

describe('Illustrer les catégories', () => {
  it('donne à chacune l’affiche d’un ajout récent, jamais deux fois la même', () => {
    const l = [film('a', { categories: ['action', 'drame'], ajout: 3 }), film('b', { categories: ['action'], ajout: 2 }), film('c', { categories: ['drame'], ajout: 1 })];
    expect(illustrer([{ id: 'action' }, { id: 'drame' }, { id: 'vide' }], l)).toEqual({ action: 'http://images.test/a.jpg', drame: 'http://images.test/c.jpg' });
  });
});
