import { beforeAll, describe, expect, it } from 'vitest';
import { construireCatalogue, type Catalogue } from '@/domaine/catalogue';
import { lireM3U } from '@/domaine/m3u';
import { chercher, chercherProgrammes } from '@/domaine/recherche';

const film = (nom: string) => `#EXTINF:-1,${nom}\nhttp://flux.test/movie/a/b/${nom.length}${nom.charCodeAt(0)}.mp4`;
let catalogue: Catalogue;
const titres = (requete: string) => chercher(catalogue, requete).films.map((f) => f.titre);

beforeAll(async () => {
  const noms = ['Le Fabuleux Destin d’Amélie Poulain (2001)', 'Spider-Man (2002)', 'Spiderman : la suite (2004)', 'Marée haute (2010)', 'La Marée (1999)', 'Les Enfants de la marée (2018)', 'Été 85 (2020)', 'Télémaque (2015)', 'Camarée (2003)'];
  catalogue = await construireCatalogue(lireM3U([...noms.map(film), '#EXTINF:-1,FR: Marée Info HD', 'http://flux.test/live/1.m3u8', '#EXTINF:-1,Les Marées S01E01', 'http://flux.test/series/a/b/3.mkv'].join('\n')), 's');
});

describe('Chercher', () => {
  it('ignore accents, majuscules, apostrophes et traits d’union', () => {
    expect(titres('AMELIE')).toEqual(['Le Fabuleux Destin d’Amélie Poulain']);
    expect(titres('d amelie poulain')).toHaveLength(1);
    expect(titres('spider man')).toEqual(['Spider-Man', 'Spiderman : la suite']);
    expect(titres('spiderman')).toEqual(['Spiderman : la suite', 'Spider-Man']);
  });

  it('place d’abord les titres qui commencent par la recherche', () => {
    expect(titres('marée')).toEqual(['Marée haute', 'La Marée', 'Les Enfants de la marée', 'Camarée']);
  });

  it('cherche les mots dans n’importe quel ordre, même incomplets', () => {
    expect(titres('poul amel')).toEqual(['Le Fabuleux Destin d’Amélie Poulain']);
    expect(titres('ete')).toEqual(['Été 85']);
  });

  it('cherche à la fois dans les chaînes, les films et les séries', () => {
    const r = chercher(catalogue, 'maree');
    expect([r.chaines.map((c) => c.nom), r.series.map((s) => s.titre), r.films.length]).toEqual([['Marée Info'], ['Les Marées'], 4]);
  });

  it('ne trouve rien sans mot à chercher', () => {
    expect(chercher(catalogue, '  ’- ')).toEqual({ chaines: [], films: [], series: [] });
    expect(titres('zzz')).toEqual([]);
  });
});

describe('Chercher dans le guide', () => {
  const p = (titre: string, debut: number, fin: number) => ({ titre, debut, fin });
  const chaines = [{ id: 'une' }, { id: 'deux' }, { id: 'sans-guide' }];
  const guide = { une: [p('Le Journal', 0, 10), p('La Marée noire', 10, 20), p('Le journal du soir', 20, 30)], deux: [p('Journal régional', 12, 14)], retiree: [p('Journal perdu', 15, 16)] };

  it('trouve les programmes en cours et à venir, dans l’ordre des heures', () => {
    expect(chercherProgrammes(guide, chaines, 'JOURNAL', 11).map((r) => [r.chaine.id, r.programme.titre])).toEqual([['deux', 'Journal régional'], ['une', 'Le journal du soir']]);
    expect(chercherProgrammes(guide, chaines, 'maree', 11).map((r) => r.programme.debut)).toEqual([10]);
  });

  it('ne trouve rien sans mot à chercher', () => {
    expect(chercherProgrammes(guide, chaines, ' ', 0)).toEqual([]);
  });
});
