import { describe, expect, it } from 'vitest';
import type { Avancement } from '@/domaine/reprise';
import { comparer, direInedits, inedits, seriesSuivies } from '@/domaine/suivi';

const saison = (s: number, n: number) => Array.from({ length: n }, (_, i) => ({ saison: s, numero: i + 1 }));
const avancement = (id: string, saison: number, numero: number, vu: boolean, date = 1): Avancement => ({ genre: 'episode', id, titre: id, saison, numero, position: vu ? 0 : 300, duree: 3000, date, vu });

describe('Les épisodes arrivés depuis la dernière fois', () => {
  const connu = comparer(undefined, saison(1, 8), 10, 100);
  it('la première fois, rien n’est nouveau', () => expect(connu).toEqual({ connus: saison(1, 8).map((e) => `1:${e.numero}`), nouveaux: [], ajout: 10, lu: 100 }));
  it('un épisode de plus est nouveau, et le reste deux semaines', () => {
    const plus = comparer(connu, saison(1, 9), 20, 200);
    expect(plus).toMatchObject({ nouveaux: ['1:9'], depuis: 200 });
    expect(comparer(plus, saison(1, 9), 20, 900)).toMatchObject({ nouveaux: ['1:9'], depuis: 200 });
    expect(comparer(plus, [...saison(1, 9), { saison: 2, numero: 1 }], 30, 300).nouveaux).toEqual(['1:9', '2:1']);
    const apres = 200 + 15 * 86_400_000;
    expect(inedits('x', plus, {}, 300)).toEqual([{ saison: 1, numero: 9 }]);
    expect(inedits('x', plus, {}, apres)).toEqual([]);
    expect(comparer(plus, saison(1, 10), 30, apres).nouveaux).toEqual(['1:10']);
  });
  it('un épisode retiré puis disparu n’est plus annoncé', () => expect(comparer(comparer(connu, saison(1, 9), 20, 200), saison(1, 8), 30, 300).nouveaux).toEqual([]));
  it('une série renumérotée ou vide ne crie pas à la nouveauté', () => {
    expect(comparer(connu, saison(3, 8), 20, 200).nouveaux).toEqual([]);
    expect(comparer(connu, [], 20, 200).connus).toHaveLength(8);
  });
});

it('suit les séries de la liste puis celles que l’on regarde', () =>
  expect(seriesSuivies(['film:x', 'serie:marees'], { a: avancement('canaux', 1, 1, true, 5), b: avancement('marees', 1, 1, true, 9), c: avancement('orbite', 1, 2, false, 7) })).toEqual(['marees', 'orbite', 'canaux']));

it('un épisode commencé ou vu n’est plus une nouvelle', () => {
  const s = { connus: ['1:1'], nouveaux: ['1:10', '1:2', '1:3'], ajout: 0, lu: 0, depuis: 0 };
  const reste = inedits('m', s, { 'serie:m:1:2': avancement('m', 1, 2, true) }, 1);
  expect(reste).toEqual([{ saison: 1, numero: 3 }, { saison: 1, numero: 10 }]);
  expect(direInedits(reste)).toBe('2 épisodes');
  expect(direInedits(reste.slice(0, 1))).toBe('S1 É3');
});
