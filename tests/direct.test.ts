import { describe, expect, it } from 'vitest';
import type { Chaine } from '@/domaine/catalogue';
import { chainesDuGroupe, decouper, demiHeure, voisine } from '@/domaine/direct';

const ch = (id: string, numero: number, categories: string[] = []): Chaine => ({ id, numero, categories, nom: id, cle: id, versions: [] });
const chaines = [ch('trois', 3, ['infos']), ch('une', 1, ['infos', 'sport']), ch('deux', 2, ['sport'])];

describe('Choisir les chaînes d’un groupe', () => {
  it('les favorites, dans l’ordre des numéros', () => {
    expect(chainesDuGroupe(chaines, 'favoris', ['trois', 'une', 'disparue']).map((c) => c.id)).toEqual(['une', 'trois']);
  });
  it('toutes, ou celles d’une catégorie', () => {
    expect(chainesDuGroupe(chaines, 'toutes', []).map((c) => c.id)).toEqual(['une', 'deux', 'trois']);
    expect(chainesDuGroupe(chaines, 'sport', []).map((c) => c.id)).toEqual(['une', 'deux']);
  });
  it('passe à la chaîne voisine, en boucle', () => {
    const l = chainesDuGroupe(chaines, 'toutes', []);
    expect(voisine(l, 'une', 1)?.id).toBe('deux');
    expect(voisine(l, 'trois', 1)?.id).toBe('une');
    expect(voisine(l, 'une', -1)?.id).toBe('trois');
    expect(voisine(l, 'absente', 1)?.id).toBe('une');
    expect(voisine([], 'une', 1)).toBeUndefined();
  });
});

describe('Dessiner le guide TV', () => {
  const t = (h: number, m = 0) => new Date(2026, 11, 28, h, m).getTime();
  const p = (titre: string, debut: number, fin: number) => ({ titre, debut, fin });

  it('commence à la demi-heure précédente', () => {
    expect(demiHeure(t(20, 47))).toBe(t(20, 30));
    expect(demiHeure(t(20, 30))).toBe(t(20, 30));
  });

  it('place les programmes, rogne ceux qui dépassent et comble les trous', () => {
    const cases = decouper([p('Avant', t(19), t(20, 30)), p('Journal', t(20), t(21)), p('Film', t(21, 10), t(23)), p('Demain', t(23, 59), t(23, 59) + 1)], t(20, 30), t(22));
    // Une minute = 4,4 points
    expect(cases.map((c) => [c.programme?.titre ?? null, Math.round(c.x), Math.round(c.largeur)])).toEqual([
      ['Journal', 0, 132],
      [null, 132, 44],
      ['Film', 176, 220],
    ]);
  });

  it('range les programmes qui se chevauchent sans les superposer', () => {
    const cases = decouper([p('A', t(20), t(21, 5)), p('B', t(21), t(22))], t(20), t(22));
    expect(cases.map((c) => [c.programme?.titre, Math.round(c.x), Math.round(c.largeur)])).toEqual([
      ['A', 0, 264],
      ['B', 264, 264],
    ]);
  });

  it('une chaîne sans guide occupe toute la ligne', () => {
    expect(decouper([], t(20), t(21))).toEqual([{ x: 0, largeur: 264 }]);
  });
});
