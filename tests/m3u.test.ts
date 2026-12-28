import * as fc from 'fast-check';
import { describe, expect, it } from 'vitest';
import { construireCatalogue } from '@/domaine/catalogue';
import { LecteurM3U, lireM3U } from '@/domaine/m3u';

const LISTE = [
  '\ufeff#EXTM3U url-tvg="http://guide.test/epg.xml.gz" x-tvg-url="http://guide.test/epg.xml.gz,http://guide.test/2.xml"',
  '#EXTINF:-1 tvg-id="" tvg-name="##### FRANCE #####" tvg-logo="" group-title="FR| GENERALISTES",##### FRANCE #####',
  'http://exemple.test:8080/moi/secret/1',
  '#EXTINF:-1 tvg-id="TF1.fr" tvg-name="FR: TF1 FHD" tvg-logo="http://images.test/tf1.png" group-title="FR| GENERALISTES",FR: TF1 FHD',
  'http://exemple.test:8080/moi/secret/2',
  '#EXTINF:-1 tvg-id="TF1.fr" tvg-name="FR: TF1 4K" tvg-logo="http://images.test/tf1.png" group-title="FR| GENERALISTES 4K",FR: TF1 4K',
  'http://exemple.test:8080/moi/secret/3',
  '#EXTINF:-1 tvg-id="eurosport.fr" group-title="FR| SPORT" catchup="default" catchup-days="3",FR: EUROSPORT 1, le direct',
  '#EXTVLCOPT:http-user-agent=Lecteur/1.0',
  'http://exemple.test:8080/live/moi/secret/4.ts',
  '#EXTINF:-1 tvg-name="Titanic, la légende (1997)" tvg-logo="http://images.test/titanic.jpg" group-title="FR| FILMS DRAME",FR - Titanic (1997) 4K',
  'http://exemple.test:8080/movie/moi/secret/50.mkv',
  '#EXTINF:-1 group-title="FR| FILMS VOSTFR",Titanic (1997) VOSTFR',
  'http://exemple.test:8080/movie/moi/secret/51.mp4',
  '#EXTINF:-1 tvg-logo="http://images.test/marees.jpg" group-title="FR| SERIES DRAME",FR - Les Marées (2026) S01 E01 - Le retour',
  'http://exemple.test:8080/series/moi/secret/70.mkv',
  '#EXTINF:-1 group-title="FR| SERIES DRAME",FR - Les Marées (2026) S01 E02',
  'http://exemple.test:8080/series/moi/secret/71.mkv',
  '#EXTINF:-1 group-title="FR| SERIES DRAME",FR - Les Marées (2026) S02E01',
  'http://exemple.test:8080/series/moi/secret/72.mkv',
  '',
].join('\r\n');

describe('Ouvrir une liste M3U', () => {
  it('sépare chaînes, films et séries, et réunit les copies d’un même contenu', async () => {
    const c = await construireCatalogue(lireM3U(LISTE), 'maison');
    expect(c.chaines.map((x) => [x.numero, x.nom, x.versions.map((v) => v.qualite), x.epg])).toEqual([
      [1, 'TF1', ['4K', 'FHD'], 'TF1.fr'],
      [2, 'EUROSPORT 1, le direct', [undefined], 'eurosport.fr'],
    ]);
    expect(c.films.map((x) => [x.titre, x.annee, x.affiche, x.versions.map((v) => [v.qualite, v.langue, v.ext])])).toEqual([
      ['Titanic', 1997, 'http://images.test/titanic.jpg', [['4K', undefined, 'mkv'], [undefined, 'VOST', 'mp4']]],
    ]);
    expect(c.series.map((x) => [x.titre, x.annee, x.episodes?.map((e) => [e.saison, e.numero, e.titre])])).toEqual([
      ['Les Marées', 2026, [[1, 1, 'Le retour'], [1, 2, undefined], [2, 1, undefined]]],
    ]);
    expect(c.categories.map((k) => [k.genre, k.nom, k.nombre, k.reunies])).toEqual([
      ['direct', 'Généralistes', 1, 2],
      ['direct', 'Sport', 1, 1],
      ['films', 'Drame', 1, 1],
      ['films', 'VOST', 1, 1],
      ['series', 'Drame', 1, 1],
    ]);
  });

  it('retient l’adresse des guides, les jours de rattrapage et les en-têtes demandés', () => {
    const b = lireM3U(LISTE);
    expect(b.guides).toEqual(['http://guide.test/epg.xml.gz', 'http://guide.test/2.xml']);
    const eurosport = b.chaines.find((c) => c.epg === 'eurosport.fr');
    expect(eurosport).toMatchObject({ rejeu: 3, acces: { adresse: 'http://exemple.test:8080/live/moi/secret/4.ts', ext: 'ts', entetes: { 'User-Agent': 'Lecteur/1.0' } } });
  });

  it('accepte une liste minimale, sans en-tête ni attributs', () => {
    const b = lireM3U('#EXTINF:0,Radio Locale\nhttps://flux.test/radio.m3u8\n#EXTGRP:Infos\n#EXTINF:-1,Cap Info\nhttps://flux.test/info.m3u8|User-Agent=Mon%20TV\nhttps://flux.test/sans-nom.m3u8');
    expect(b.chaines.map((c) => [c.nom, c.categories, c.acces.entetes])).toEqual([
      ['Radio Locale', [], undefined],
      ['Cap Info', ['Infos'], { 'User-Agent': 'Mon TV' }],
      ['sans-nom.m3u8', [], undefined],
    ]);
  });

  it('range une chaîne dans chacun de ses groupes', () => {
    const b = lireM3U('#EXTINF:-1 group-title="Sport;Football",Stade\nhttp://flux.test/1.m3u8');
    expect(b.chaines[0]?.categories).toEqual(['Sport', 'Football']);
  });

  it.each([
    ['Breaking Bad S05E14', 'Breaking Bad', 5, 14],
    ['Breaking Bad - S05 E14 - Ozymandias', 'Breaking Bad', 5, 14],
    ['Breaking Bad Saison 5 Épisode 14', 'Breaking Bad', 5, 14],
    ['Breaking Bad 5x14', 'Breaking Bad', 5, 14],
    ['One Piece S01 E1085', 'One Piece', 1, 1085],
  ])('reconnaît l’épisode dans « %s »', (nom, serie, saison, numero) => {
    const b = lireM3U(`#EXTINF:-1,${nom}\nhttp://flux.test/series/a/b/9.mkv`);
    expect(b.series[0]?.nom).toBe(serie);
    expect(b.series[0]?.episodes?.[0]).toMatchObject({ saison, numero });
  });

  it('donne le même résultat quel que soit le découpage du téléchargement', async () => {
    const entier = lireM3U(LISTE);
    await fc.assert(
      fc.property(fc.array(fc.integer({ min: 1, max: 97 }), { minLength: 1, maxLength: 60 }), (tailles) => {
        const lecteur = new LecteurM3U();
        let i = 0;
        for (let k = 0; i < LISTE.length; k++) {
          const pas = tailles[k % tailles.length] as number;
          lecteur.pousser(LISTE.slice(i, i + pas));
          i += pas;
        }
        expect(lecteur.terminer()).toEqual(entier);
      }),
    );
  });

  it('ne plante sur aucun texte', async () => {
    await fc.assert(fc.property(fc.string({ unit: 'binary', maxLength: 300 }), (t) => void lireM3U(t)));
    await fc.assert(fc.property(fc.array(fc.constantFrom('#EXTINF:', '-1', ' ', '"', 'tvg-id=', 'group-title="', ',', '\n', '\r', 'http://a.b/c', '.mkv', 'S01E', '|', '%', '=', '&'), { maxLength: 40 }), (t) => void lireM3U(t.join(''))));
  });
});
