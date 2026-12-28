import { describe, expect, it } from 'vitest';
import { ErreurSource, type Options } from '@/domaine/reseau';
import { cleValable, completerFiche, creerTmdb, reunirSaga } from '@/domaine/tmdb';

const CLE = '0123456789abcdef0123456789abcdef';
function monter(reponses: Record<string, unknown>, cle = CLE) {
  const demandes: { adresse: URL; options?: Options }[] = [];
  const tmdb = creerTmdb(cle, async (adresse, options) => {
    const u = new URL(adresse);
    demandes.push({ adresse: u, options });
    const r = reponses[u.pathname.slice(2)];
    if (r instanceof Error) throw r;
    return r ?? {};
  });
  return { tmdb, demandes };
}

describe('La clé', () => {
  it('accepte les deux formes que donne TMDB', () => {
    expect(cleValable(CLE)).toBe(true);
    expect(cleValable('eyJhbGci.eyJhdWQi.abc-_9')).toBe(true);
    expect(cleValable('ma clé')).toBe(false);
  });
  it('un jeton voyage dans un en-tête, jamais dans l’adresse', async () => {
    const { tmdb, demandes } = monter({}, 'eyJa.eyJb.c');
    await tmdb.verifier();
    expect(demandes[0]?.adresse.search).not.toContain('eyJ');
    expect(demandes[0]?.options?.entetes?.Authorization).toBe('Bearer eyJa.eyJb.c');
  });
  it('distingue une clé refusée d’une panne', async () => {
    expect(await monter({ '/configuration': new ErreurSource('refuse') }).tmdb.verifier()).toBe(false);
    await expect(monter({ '/configuration': new ErreurSource('injoignable') }).tmdb.verifier()).rejects.toThrow();
  });
});

describe('Trouver le bon titre', () => {
  const results = [
    { id: 1, title: 'Dune', release_date: '1984-12-14' },
    { id: 2, title: 'Dune', release_date: '2021-09-15' },
    { id: 3, title: 'Dune : Deuxième partie', original_title: 'Dune: Part Two', release_date: '2024-02-27' },
  ];
  const { tmdb } = monter({ '/search/movie': { results } });
  it.each([
    ['Dune', 2021, '2'],
    ['Dune', 1985, '1'],
    ['Dune Part Two', 2024, '3'],
    ['Dune', 2000, undefined],
    ['Dunes', 2021, undefined],
  ])('%s (%s) donne %s', async (titre, annee, id) => expect(await tmdb.trouver('film', { titre, annee })).toBe(id));
});

describe('Lire une fiche', () => {
  it('garde l’essentiel, en préférant la bande-annonce française', async () => {
    const { tmdb } = monter({
      '/movie/2': {
        overview: 'Un désert.', runtime: 155, vote_average: 7.78, genres: [{ name: 'Science-fiction' }], backdrop_path: '/f.jpg', poster_path: null,
        belongs_to_collection: { id: 9, name: 'Dune - Saga' },
        credits: { cast: [{ id: 5, name: 'Rebecca F.', character: 'Jessica', profile_path: '/r.jpg' }], crew: [{ name: 'Denis V.', job: 'Director' }, { name: 'X', job: 'Producer' }] },
        videos: { results: [{ site: 'YouTube', type: 'Trailer', key: 'anglaise', iso_639_1: 'en' }, { site: 'YouTube', type: 'Trailer', key: 'francaise', iso_639_1: 'fr' }] },
      },
    });
    expect(await tmdb.fiche('film', '2')).toEqual({
      tmdb: '2', resume: 'Un désert.', duree: 9300, note: 7.8, genres: ['Science-fiction'], fond: 'https://image.tmdb.org/t/p/original/f.jpg', realisation: 'Denis V.', bandeAnnonce: 'francaise',
      saga: { id: 9, nom: 'Dune' }, acteurs: [{ id: 5, nom: 'Rebecca F.', role: 'Jessica', photo: 'https://image.tmdb.org/t/p/original/r.jpg' }],
    });
  });
  it('une réponse vide n’efface rien de la fiche du fournisseur', async () => {
    const f = completerFiche({ resume: 'Du fournisseur', fond: 'http://x/f.jpg' }, await monter({}).tmdb.fiche('serie', '4'));
    expect(f).toEqual({ resume: 'Du fournisseur', fond: 'http://x/f.jpg', tmdb: '4', acteurs: [] });
  });
  it('range une saga par date et laisse de côté les films sans date', async () => {
    const parts = [{ id: 3, title: 'Trois', release_date: '2027-01-01' }, { id: 1, title: 'Un', release_date: '2021-01-01' }, { id: 8, title: 'Un jour', release_date: '' }];
    expect((await monter({ '/collection/9': { parts } }).tmdb.saga(9)).map((p) => p.titre)).toEqual(['Un', 'Trois']);
  });
  it('retrouve au catalogue les films d’une saga, par fiche ou par titre et année', () => {
    const saga = [{ tmdb: '1', titre: 'Dune', annee: 2021 }, { tmdb: '2', titre: 'Dune : Deuxième partie', annee: 2024 }];
    const films = [{ id: 'b', cle: 'dune partie 2', tmdb: '2' }, { id: 'vieux', cle: 'dune', annee: 1984 }, { id: 'a', cle: 'dune', annee: 2021 }];
    expect(reunirSaga(saga, films).map((f) => f.id)).toEqual(['a', 'b']);
    expect(reunirSaga(saga, films.slice(0, 2))).toEqual([]);
  });
  it('ignore les faux titres d’épisodes', async () => {
    const episodes = [{ episode_number: 1, name: 'Épisode 1', overview: '' }, { episode_number: 2, name: 'Le retour', runtime: 50 }];
    const lus = await monter({ '/tv/4/season/1': { episodes } }).tmdb.saison('4', 1);
    expect(lus.map((e) => e.titre)).toEqual([undefined, 'Le retour']);
  });
});
