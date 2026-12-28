import { describe, expect, it } from 'vitest';
import { distinctes, retrouverVersion, signature, type Version } from '@/domaine/catalogue';

const vf: Version = { source: 'x', flux: '1', ext: 'mp4', qualite: 'HD', langue: 'VF', pays: 'FR' };
const vost: Version = { source: 'x', flux: '2', ext: 'mkv', qualite: 'HD', langue: 'VOST', pays: 'FR' };

describe('Se souvenir de la version choisie', () => {
  it('la retrouve après une actualisation, même si le fournisseur a changé ses numéros', () => {
    const apres = [{ ...vf, flux: '801' }, { ...vost, flux: '802' }];
    expect(retrouverVersion(apres, signature(vost))?.flux).toBe('802');
  });

  it('accepte la même langue et la même qualité dans un autre format', () => {
    expect(retrouverVersion([vf, { ...vost, ext: 'mp4' }], signature(vost))?.langue).toBe('VOST');
  });

  it('n’en impose pas une autre quand elle a disparu', () => {
    expect(retrouverVersion([vf], signature(vost))).toBeUndefined();
    expect(retrouverVersion([vf], undefined)).toBeUndefined();
  });

  it('ne garde jamais l’adresse, qui contient les codes', () => {
    expect(signature({ source: 'm', adresse: 'http://exemple.test/movie/moi/motsecret/7.mp4', ext: 'mp4' })).not.toMatch(/motsecret|moi/);
  });

  it('ne propose qu’une fois deux copies identiques', () => {
    expect(distinctes([vf, vost, { ...vf, flux: '3' }]).map((v) => v.flux)).toEqual(['1', '2']);
  });
});
