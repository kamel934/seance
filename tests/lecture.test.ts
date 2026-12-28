import { describe, expect, it } from 'vitest';
import type { Version } from '@/domaine/catalogue';
import { adresseRejeu, apresErreur, essais, essaisTele, nomLangue, nomDefinition } from '@/domaine/lecture';
import type { Source } from '@/domaine/source';

const xtream = (hls: boolean): Source => ({ id: 'x', nom: 'Maison', hls, acces: { genre: 'xtream', serveur: 'http://exemple.test:8080', utilisateur: 'jean@mail', motDePasse: 'a/b' } });
const m3u: Source = { id: 'm', nom: 'Liste', acces: { genre: 'm3u', lien: 'http://listes.test/a.m3u' } };
const sources = (hls = true) => [xtream(hls), m3u];
const court = (l: ReturnType<typeof essais>) => l.map((e) => `${e.moteur}${e.hls ? ' hls' : ''} ${e.adresse}`);

describe('Choisir l’adresse et le lecteur', () => {
  it('direct d’un compte Xtream : HLS avec le lecteur d’Apple, puis le flux brut avec VLC', () => {
    const v: Version[] = [{ source: 'x', flux: '12' }];
    expect(court(essais('direct', v, sources(), true))).toEqual(['apple hls http://exemple.test:8080/live/jean%40mail/a%2Fb/12.m3u8', 'vlc http://exemple.test:8080/live/jean%40mail/a%2Fb/12.ts']);
    expect(court(essais('direct', v, sources(), false))).toEqual(['apple hls http://exemple.test:8080/live/jean%40mail/a%2Fb/12.m3u8']);
  });

  it('direct d’un compte sans HLS : VLC d’abord', () => {
    expect(essais('direct', [{ source: 'x', flux: '12' }], sources(false), true).map((e) => e.moteur)).toEqual(['vlc', 'apple']);
  });

  it('film MP4 : lecteur d’Apple, puis VLC en secours ; MKV : VLC seulement', () => {
    expect(court(essais('film', [{ source: 'x', flux: '5', ext: 'mp4' }], sources(), true))).toEqual(['apple http://exemple.test:8080/movie/jean%40mail/a%2Fb/5.mp4', 'vlc http://exemple.test:8080/movie/jean%40mail/a%2Fb/5.mp4']);
    expect(court(essais('episode', [{ source: 'x', flux: '6', ext: 'mkv' }], sources(), true))).toEqual(['vlc http://exemple.test:8080/series/jean%40mail/a%2Fb/6.mkv']);
  });

  it('sans VLC, saute les versions que l’iPhone ne sait pas lire', () => {
    const versions: Version[] = [{ source: 'x', flux: '1', ext: 'mkv', qualite: '4K' }, { source: 'x', flux: '2', ext: 'mp4', qualite: 'HD' }];
    expect(court(essais('film', versions, sources(), false))).toEqual(['apple http://exemple.test:8080/movie/jean%40mail/a%2Fb/2.mp4']);
    expect(essais('film', versions.slice(0, 1), sources(), false)).toEqual([]);
  });

  it('commence par la version choisie, puis essaie les autres', () => {
    const versions: Version[] = [{ source: 'x', flux: '1', ext: 'mp4' }, { source: 'x', flux: '2', ext: 'mp4' }];
    expect(essais('film', versions, sources(), false, versions[1]).map((e) => e.version.flux)).toEqual(['2', '1']);
  });

  it.each([
    ['http://exemple.test:8080/moi/secret/2', ['apple hls http://exemple.test:8080/live/moi/secret/2.m3u8', 'vlc http://exemple.test:8080/moi/secret/2']],
    ['http://exemple.test:8080/live/moi/secret/2.ts', ['apple hls http://exemple.test:8080/live/moi/secret/2.m3u8', 'vlc http://exemple.test:8080/live/moi/secret/2.ts']],
    ['https://flux.test/info.m3u8?cle=1', ['apple hls https://flux.test/info.m3u8?cle=1', 'vlc https://flux.test/info.m3u8?cle=1']],
    ['https://flux.test/direct', ['apple hls https://flux.test/direct', 'vlc https://flux.test/direct']],
    ['rtmp://flux.test/direct', ['vlc rtmp://flux.test/direct']],
  ])('direct d’une liste M3U : %s', (adresse, attendu) => {
    expect(court(essais('direct', [{ source: 'm', adresse, ext: /\.(\w+)(?:\?|$)/.exec(adresse.slice(10))?.[1] }], sources(), true))).toEqual(attendu);
  });

  it('transmet les en-têtes demandés par la liste', () => {
    expect(essais('direct', [{ source: 'm', adresse: 'https://flux.test/a.m3u8', ext: 'm3u8', entetes: { Referer: 'https://flux.test' } }], sources(), false)[0]?.entetes).toEqual({ Referer: 'https://flux.test' });
  });

  it('ignore une version dont la source a été retirée', () => {
    expect(essais('film', [{ source: 'disparue', flux: '1', ext: 'mp4' }], sources(), true)).toEqual([]);
  });
});

describe('Envoyer sur une télé', () => {
  it('pour un Chromecast : HLS et MP4 d’abord, jamais de flux brut ni de format inconnu', () => {
    const tele = (genre: 'direct' | 'film', versions: Version[]) => essaisTele({ genre, versions }, sources()).map((e) => `${e.type} ${e.adresse}`);
    expect(tele('direct', [{ source: 'x', flux: '12' }])).toEqual(['application/x-mpegurl http://exemple.test:8080/live/jean%40mail/a%2Fb/12.m3u8']);
    expect(tele('film', [{ source: 'x', flux: '1', ext: 'mkv' }, { source: 'x', flux: '2', ext: 'mp4' }])).toEqual(['video/mp4 http://exemple.test:8080/movie/jean%40mail/a%2Fb/2.mp4', 'video/x-matroska http://exemple.test:8080/movie/jean%40mail/a%2Fb/1.mkv']);
    expect(tele('film', [{ source: 'x', flux: '1', ext: 'avi' }])).toEqual([]);
    expect(tele('direct', [{ source: 'm', adresse: 'rtmp://flux.test/une' }])).toEqual([]);
  });

  const vf = { source: 'x', flux: '1', ext: 'mkv', langue: 'VF' as const };
  const vost = { source: 'x', flux: '2', ext: 'mp4', langue: 'VOST' as const };
  const flux = (versions: Version[], choisie?: Version) => essaisTele({ genre: 'film', versions, choisie }, sources()).map((e) => /(\d+)\.\w+$/.exec(e.adresse)?.[1]);

  it('la langue compte plus que le format : la VF en MKV avant la VOST en MP4', () => {
    expect(flux([vf, vost])).toEqual(['1', '2']);
    expect(flux([vf, { ...vf, flux: '3', ext: 'mp4' }, vost])).toEqual(['3', '1', '2']);
    // Une liste française sans étiquette est en VF.
    expect(flux([{ ...vf, langue: undefined, pays: 'FR' }, { ...vf, flux: '3', ext: 'mp4' }, vost])).toEqual(['3', '1', '2']);
  });

  it('la version choisie à la main passe avant tout, puis la même langue', () => {
    expect(flux([vf, { ...vf, flux: '3', ext: 'mp4' }, vost], vf)).toEqual(['1', '3', '2']);
    expect(flux([vf, vost, { ...vost, flux: '4', ext: 'mkv' }], vost)).toEqual(['2', '4', '1']);
  });
});

describe('Revoir un programme passé', () => {
  it('utilise l’heure écrite par le serveur et une durée en minutes', () => {
    const debut = Date.UTC(2026, 11, 28, 19, 45);
    expect(adresseRejeu(xtream(true), '12', { debut, fin: debut + 95 * 60_000, titre: 'Film', rejeu: '2026-12-28 20:45:00' })).toBe('http://exemple.test:8080/timeshift/jean%40mail/a%2Fb/95/2026-12-28:20-45/12.m3u8');
    expect(adresseRejeu(xtream(true), '12', { debut, fin: debut + 60_000, titre: 'Film' })).toBeUndefined();
    expect(adresseRejeu(m3u, '12', { debut, fin: debut + 60_000, titre: 'Film', rejeu: '2026-12-28 20:45:00' })).toBeUndefined();
  });
});

describe('Quand la vidéo s’arrête toute seule', () => {
  const direct = { direct: true, aLu: true, reprises: 0, rang: 0, nombre: 2 };
  it('un direct qui marchait est relancé, de plus en plus lentement, puis on essaie autrement', () => {
    const attentes: number[] = [];
    let e = direct;
    for (;;) {
      const suite = apresErreur(e);
      if (!suite || suite.rang !== e.rang) {
        expect(suite).toEqual({ rang: 1, reprises: 0, attente: 0 });
        break;
      }
      attentes.push(suite.attente);
      e = { ...e, reprises: suite.reprises };
    }
    expect(attentes).toEqual([500, 1000, 2000, 4000, 8000]);
  });
  it('ce qui n’a jamais démarré passe tout de suite à l’essai suivant', () => {
    expect(apresErreur({ ...direct, aLu: false })).toEqual({ rang: 1, reprises: 0, attente: 0 });
  });
  it('sans autre essai, c’est une panne', () => {
    expect(apresErreur({ ...direct, aLu: false, rang: 1 })).toBeUndefined();
    expect(apresErreur({ ...direct, direct: false, reprises: 2, rang: 1 })).toBeUndefined();
  });
});

describe('Nommer une langue', () => {
  it.each([
    ['fr', '', 'Français'],
    ['fre', 'fre', 'Français'],
    ['fra', 'VFF Atmos', 'Français, VFF Atmos'],
    ['en-US', 'English', 'Anglais'],
    ['', 'Commentaires', 'Commentaires'],
    ['und', '', 'Piste 3'],
    ['ar', 'Arabic', 'Arabe'],
  ])('%s, « %s »', (code, nom, attendu) => expect(nomLangue(code, nom, 3)).toBe(attendu));
});

it.each([
  [3840, 1600, '4K'],
  [1920, 1080, '1080p'],
  [1920, 800, '1080p'],
  [1440, 1080, '1080p'],
  [1280, 720, '720p'],
  [720, 576, '576p'],
  [320, 180, '180p'],
])('%i × %i s’appelle %s', (largeur, hauteur, nom) => expect(nomDefinition({ largeur, hauteur })).toBe(nom));
