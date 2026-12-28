import { describe, expect, it } from 'vitest';
import { ceSoir, chaineDeSport, estMatch, matchsDuJour, programmeDuSoir } from '@/domaine/soir';
import type { Programme } from '@/domaine/xtream';

const a = (h: number, m = 0, jour = 28) => new Date(2026, 11, jour, h, m).getTime();
const p = (titre: string, debut: number, minutes: number): Programme => ({ titre, debut, fin: debut + minutes * 60_000 });

const SOIREE = [p('Journal', a(20), 35), p('Météo', a(20, 35), 10), p('Clips', a(20, 45), 5), p('Le Grand Film', a(20, 50), 125), p('Débat', a(22, 55), 60)];

describe('Le programme de la soirée', () => {
  it('est le film de 20 h 50, pas la météo', () => expect(programmeDuSoir(SOIREE, a(15))?.titre).toBe('Le Grand Film'));
  it('reste le film pendant qu’il passe, puis devient la suite', () => {
    expect(programmeDuSoir(SOIREE, a(22))?.titre).toBe('Le Grand Film');
    expect(programmeDuSoir(SOIREE, a(23))?.titre).toBe('Débat');
  });
  it('après minuit, parle encore de la soirée commencée la veille', () => expect(programmeDuSoir([p('Nuit du blues', a(23, 30), 180), p('Demain', a(20, 50, 29), 120)], a(0, 30, 29))?.titre).toBe('Nuit du blues'));
  it('à défaut de long programme, prend le plus long', () => expect(programmeDuSoir([p('Dessin animé', a(20, 40), 10), p('Série', a(20, 50), 26)], a(12))?.titre).toBe('Série'));
  it('oublie les chaînes sans guide', () => expect(ceSoir([{ id: 'une' }, { id: 'deux' }], { une: SOIREE }, a(12)).map((x) => x.chaine.id)).toEqual(['une']));
});

describe('Reconnaître un match', () => {
  it.each(['Marseille – Lyon', 'Lens / Lille', 'Real Madrid vs Barcelone', 'Tennis, la finale à Lille', 'Formule 1 : Grand Prix de Monaco', 'Football : France - Espagne'])('%s, sur une chaîne de sport', (t) => expect(estMatch(t, true)).toBe(true));
  it.each(['Le débrief', 'Avant-match', 'Football : le résumé', 'Rediffusion : Lens - Lille', 'L’Équipe du soir', 'Rallye-raid'])('mais pas %s', (t) => expect(estMatch(t, true)).toBe(false));
  it('ailleurs, il faut aussi le nom d’un sport', () => {
    expect(estMatch('Rugby : France - Irlande', false)).toBe(true);
    expect(estMatch('Tom - Jerry', false)).toBe(false);
    expect(estMatch('Tennis, la finale', false)).toBe(false);
  });
  it.each([['beIN Sports 1', true], ['L’Équipe', true], ['Arte', false], ['Transport TV', false]])('%s', (nom, oui) => expect(chaineDeSport({ nom }, [])).toBe(oui));
});

describe('Les matchs du jour', () => {
  const chaines = [{ id: 's1' }, { id: 's2' }, { id: 'une' }];
  const guide = {
    s1: [p('Lens – Lille', a(15), 120), p('Marseille – Lyon', a(21), 120), p('Nantes – Brest', a(21, 0, 29), 120)],
    s2: [p('MARSEILLE - LYON', a(20, 58), 125), p('Boxe', a(2, 0, 29), 90)],
    une: [p('Tom - Jerry', a(18), 60)],
  };
  it('par heure, sans doublon, sans ceux de demain ni ceux déjà finis', () => {
    expect(matchsDuJour(chaines, guide, (c) => c.id !== 'une', a(18)).map((x) => x.programme.titre)).toEqual(['MARSEILLE - LYON', 'Boxe']);
    expect(matchsDuJour(chaines, guide, (c) => c.id !== 'une', a(16))[0]?.programme.titre).toBe('Lens – Lille');
  });
});
