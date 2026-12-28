import { describe, expect, it } from 'vitest';
import { date, duree, heure, jour, minutage, nombre, quand, reste, octets } from '@/domaine/temps';

describe('Écrire les heures et les nombres comme en France', () => {
  it.each([
    [new Date(2026, 11, 28, 20, 47), '20\u00a0h\u00a047'],
    [new Date(2026, 11, 28, 21, 0), '21\u00a0h'],
    [new Date(2026, 11, 28, 0, 5), '0\u00a0h\u00a005'],
  ])('l’heure %s', (d, attendu) => expect(heure(d.getTime())).toBe(attendu));

  it.each([
    [134 * 60, '2\u00a0h\u00a014'],
    [120 * 60, '2\u00a0h'],
    [52 * 60, '52\u00a0min'],
    [40, '1\u00a0min'],
    [65 * 60 + 40, '1\u00a0h\u00a006'],
  ])('une durée de %i secondes', (s, attendu) => expect(duree(s)).toBe(attendu));

  it('le temps restant', () => {
    expect(reste(1200, 4320)).toBe('reste 52\u00a0min');
    expect(reste(0, 7200)).toBe('reste 2\u00a0h');
  });

  it.each([
    [0, '0'],
    [842, '842'],
    [8248, '8\u202f248'],
    [104000, '104\u202f000'],
    [1234567, '1\u202f234\u202f567'],
  ])('le nombre %i', (n, attendu) => expect(nombre(n)).toBe(attendu));

  it.each([
    [75, '1:15'],
    [3675, '1:01:15'],
    [5, '0:05'],
    [-90, '-1:30'],
  ])('le minutage de %i secondes', (s, attendu) => expect(minutage(s)).toBe(attendu));

  it('une date entière', () => {
    expect(date(new Date(2027, 2, 14, 9).getTime())).toBe('14 mars 2027');
    expect(date(new Date(2027, 0, 1).getTime())).toBe('1er janvier 2027');
  });

  it.each([
    ['en cours', [28, 20, 30], [28, 22, 50], 'En ce moment, jusqu’à 22\u00a0h\u00a050'],
    ['plus tard ce soir', [28, 21, 10], [28, 22, 50], 'Ce soir à 21\u00a0h\u00a010'],
    ['après minuit', [29, 0, 10], [29, 1, 0], 'Cette nuit à 0\u00a0h\u00a010'],
    ['demain', [29, 20, 50], [29, 22, 0], 'Demain à 20\u00a0h\u00a050'],
    ['terminé', [28, 14, 0], [28, 15, 0], 'Aujourd’hui à 14\u00a0h'],
  ] as const)('le moment d’un programme : %s', (_nom, d, f, attendu) => {
    const t = ([j, h, m]: readonly [number, number, number]) => new Date(2026, 11, j, h, m).getTime();
    expect(quand(t(d), t(f), t([28, 20, 47]))).toBe(attendu);
  });

  it('le jour, par rapport à maintenant', () => {
    const maintenant = new Date(2026, 11, 28, 23, 30).getTime();
    expect(jour(new Date(2026, 11, 28, 1).getTime(), maintenant)).toBe('Aujourd’hui');
    expect(jour(new Date(2026, 11, 29, 0, 10).getTime(), maintenant)).toBe('Demain');
    expect(jour(new Date(2026, 11, 27, 23).getTime(), maintenant)).toBe('Hier');
    expect(jour(new Date(2027, 0, 1, 12).getTime(), maintenant)).toBe('Vendredi 1er janvier');
  });
});

it.each([[1_430_000_000, '1,4\u00a0Go'], [23_600_000_000, '24\u00a0Go'], [320_400_000, '320\u00a0Mo'], [0, '0\u00a0Mo']])('%i octets : %s', (n, texte) => expect(octets(n)).toBe(texte));
