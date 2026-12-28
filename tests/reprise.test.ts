import { describe, expect, it } from 'vitest';
import { aReprendre, episodeAVoir, estVu, noter, progression, type Avancements } from '@/domaine/reprise';

const FILM = { genre: 'film', id: 'titanic-1997', titre: 'Titanic' } as const;
const EPISODE = (numero: number, saison = 1) => ({ genre: 'episode', id: 'marees-2026', titre: 'Les Marées', saison, numero }) as const;
const H = 3600;

describe('Reprendre là où on s’est arrêté', () => {
  it('retient la position d’un film et la propose à la reprise', () => {
    const a = noter({}, FILM, 1800, 2 * H, 1000);
    expect(aReprendre(a).map((x) => [x.titre, x.position, progression(x)])).toEqual([['Titanic', 1800, 0.25]]);
  });

  it('oublie un film à peine ouvert', () => {
    expect(aReprendre(noter({}, FILM, 12, 2 * H, 1000))).toEqual([]);
  });

  it('retire de la reprise un film terminé, générique compris', () => {
    expect([estVu(0.91 * 2 * H, 2 * H), estVu(0.93 * 2 * H, 2 * H), estVu(24 * 60 - 170, 24 * 60), estVu(100, 0)]).toEqual([false, true, true, false]);
    let a = noter({}, FILM, 1800, 2 * H, 1000);
    a = noter(a, FILM, 2 * H - 60, 2 * H, 2000);
    expect(aReprendre(a)).toEqual([]);
    expect(a['film:titanic-1997']?.vu).toBe(true);
  });

  it('range du plus récent au plus ancien, une seule fois par série', () => {
    let a: Avancements = {};
    a = noter(a, EPISODE(1), 600, 50 * 60, 1000);
    a = noter(a, FILM, 1800, 2 * H, 2000);
    a = noter(a, EPISODE(2), 900, 50 * 60, 3000);
    expect(aReprendre(a).map((x) => [x.titre, x.numero])).toEqual([['Les Marées', 2], ['Titanic', undefined]]);
  });

  it('propose l’épisode suivant quand le précédent est terminé', () => {
    const a = noter({}, EPISODE(1), 50 * 60, 50 * 60, 1000, EPISODE(2));
    expect(aReprendre(a).map((x) => [x.numero, x.position])).toEqual([[2, 0]]);
  });

  it('retire une série dont le dernier épisode est terminé', () => {
    let a = noter({}, EPISODE(7), 600, 50 * 60, 500);
    a = noter(a, EPISODE(8), 50 * 60, 50 * 60, 1000);
    expect(aReprendre(a)).toEqual([]);
  });
});

describe('Le bon épisode sur la fiche d’une série', () => {
  const episodes = [1, 2].flatMap((saison) => [1, 2, 3].map((numero) => ({ saison, numero })));

  it('commence au premier, continue, puis passe au suivant et à la saison d’après', () => {
    expect(episodeAVoir(episodes, {}, 'marees-2026')).toEqual({ episode: { saison: 1, numero: 1 }, position: 0, commence: false });
    let a = noter({}, EPISODE(2), 700, 50 * 60, 1000);
    expect(episodeAVoir(episodes, a, 'marees-2026')).toEqual({ episode: { saison: 1, numero: 2 }, position: 700, commence: true });
    a = noter(a, EPISODE(3), 50 * 60, 50 * 60, 2000);
    expect(episodeAVoir(episodes, a, 'marees-2026')).toEqual({ episode: { saison: 2, numero: 1 }, position: 0, commence: true });
  });

  it('revient au début quand tout est vu', () => {
    const a = noter({}, EPISODE(3, 2), 50 * 60, 50 * 60, 2000);
    expect(episodeAVoir(episodes, a, 'marees-2026')).toEqual({ episode: { saison: 1, numero: 1 }, position: 0, commence: false });
    expect(episodeAVoir([], a, 'marees-2026')).toBeUndefined();
  });
});

describe('Après la fin d’un titre', () => {
  it('garde la suite proposée pendant tout le générique', () => {
    let a = noter({}, EPISODE(1), 47 * 60, 50 * 60, 1000, EPISODE(2));
    a = noter(a, EPISODE(1), 47 * 60 + 5, 50 * 60, 6000, EPISODE(2));
    a = noter(a, EPISODE(1), 50 * 60, 50 * 60, 11_000, EPISODE(2));
    expect(aReprendre(a).map((x) => x.numero)).toEqual([2]);
  });

  it('rouvrir un instant un épisode déjà vu ne le remet pas en cours', () => {
    let a = noter({}, EPISODE(1), 50 * 60, 50 * 60, 1000, EPISODE(2));
    a = noter(a, EPISODE(1), 6, 50 * 60, 9000, EPISODE(2));
    expect(a['serie:marees-2026:1:1']?.vu).toBe(true);
    expect(aReprendre(a).map((x) => x.numero)).toEqual([2]);
  });

  it('revoir vraiment un film déjà vu le remet en cours', () => {
    let a = noter({}, FILM, 2 * H, 2 * H, 1000);
    a = noter(a, FILM, 600, 2 * H, 2000);
    expect(aReprendre(a).map((x) => x.position)).toEqual([600]);
  });
});
