import { describe, expect, it } from 'vitest';
import { aLaTaille, couleurBlurhash, enFond } from '@/domaine/images';

const luminosite = (c: string) => [1, 3, 5].reduce((s, k) => s + parseInt(c.slice(k, k + 2), 16), 0) / 765;

describe('Adapter les images des fournisseurs', () => {
  it('demande à TMDB la bonne taille et laisse les autres adresses intactes', () => {
    const affiche = 'https://image.tmdb.org/t/p/w600_and_h900_bestv2/abc.jpg';
    expect(aLaTaille(affiche, 'vignette')).toBe('https://image.tmdb.org/t/p/w300/abc.jpg');
    expect(aLaTaille(affiche, 'plein')).toBe('https://image.tmdb.org/t/p/original/abc.jpg');
    expect(aLaTaille('http://images.test/a/b.jpg', 'vignette')).toBe('http://images.test/a/b.jpg');
  });

  it('tire d’une affiche un fond toujours assez sombre pour du texte blanc', () => {
    for (const c of [[255, 255, 255], [250, 200, 40], [0, 0, 0], [30, 90, 200], [128, 128, 128]] as [number, number, number][]) expect(luminosite(enFond(c))).toBeLessThan(0.26);
    expect(enFond([200, 60, 40])).toMatch(/^#[4-6]/); // reste rouge
  });

  it('lit la couleur moyenne d’une empreinte blurhash', () => {
    // « HV6n » en base 83 : 17·83³ + 31·83² + 6·83 + 49 = 9 934 485 = 0x979695
    expect(couleurBlurhash('LEHV6nWB2yk8pyo0adR*.7kCMdnj')).toEqual([0x97, 0x96, 0x95]);
  });
});
