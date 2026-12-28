import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { essaisTele } from '@/domaine/lecture';
import type { Media } from '@/domaine/seance';
import type { Source } from '@/domaine/source';
import { creerTele, type EtatTele, type Lien, type VideoTele } from '@/domaine/tele';

const sources: Source[] = [{ id: 'x', nom: 'Maison', acces: { genre: 'xtream', serveur: 'http://exemple.test', utilisateur: 'moi', motDePasse: 'secret' } }];
const salon = { id: 'c1', nom: 'Salon' };

const film: Media = {
  cle: 'film:veilleuse',
  genre: 'film',
  titre: 'La Veilleuse',
  image: 'http://img.test/v.jpg',
  versions: [{ source: 'x', flux: '1', ext: 'mkv' }, { source: 'x', flux: '2', ext: 'mp4' }],
  depart: 600,
  repere: { genre: 'film', id: 'veilleuse', titre: 'La Veilleuse' },
};
const chaine: Media = { cle: 'direct:une', genre: 'direct', titre: 'Une', versions: [{ source: 'x', flux: '1001' }] };
const episode = (numero: number, suivant?: number): Media => ({
  cle: `serie:marees:1:${numero}`,
  genre: 'episode',
  titre: 'Les Marées',
  sousTitre: `S1 É${numero}`,
  versions: [{ source: 'x', flux: String(numero), ext: 'mp4' }],
  repere: { genre: 'episode', id: 'marees', titre: 'Les Marées', saison: 1, numero },
  ...(suivant ? { suivant: { genre: 'episode' as const, id: 'marees', titre: 'Les Marées', saison: 1, numero: suivant } } : {}),
});

function monter({ connecter = () => Promise.resolve() }: { connecter?: () => Promise<void> } = {}) {
  const journal: string[] = [];
  const videos: VideoTele[] = [];
  const notes: [string, number, number][] = [];
  let etat!: EtatTele;
  const lien: Lien = {
    connecter: (id) => (journal.push(`connecter ${id}`), connecter()),
    quitter: () => (journal.push('quitter'), Promise.resolve()),
    charger: (v) => (journal.push(`charger ${v.adresse}`), videos.push(v), Promise.resolve()),
    lire: () => (journal.push('lire'), Promise.resolve()),
    pause: () => (journal.push('pause'), Promise.resolve()),
    aller: (t) => (journal.push(`aller ${t}`), Promise.resolve()),
    volume: (v) => (journal.push(`volume ${v}`), Promise.resolve()),
    vitesse: (v) => (journal.push(`vitesse ${v}`), v > 2 ? Promise.reject(new Error('trop vite')) : Promise.resolve()),
    pistes: (l) => (journal.push(`pistes ${l.join('+')}`), Promise.resolve()),
  };
  const tele = creerTele({
    lien,
    essais: (m) => essaisTele(m, sources),
    publier: (e) => (etat = e),
    noter: (m, position, duree) => notes.push([m.cle, position, duree]),
    suivant: (m) => (m.suivant?.genre === 'episode' ? episode(m.suivant.numero ?? 0) : undefined),
    retrouver: (cle) => Promise.resolve(cle === film.cle ? film : undefined),
  });
  return { tele, journal, videos, notes, etat: () => etat };
}
/** Salon connecté, et cette vidéo en train de passer. */
async function regarder(media: Media) {
  const m = monter();
  m.tele.connecter(salon, media);
  m.tele.signaler({ type: 'connecte', appareil: salon, volume: 0.4 });
  await vi.advanceTimersByTimeAsync(0);
  m.tele.signaler({ type: 'etat', etat: 'joue' });
  await vi.advanceTimersByTimeAsync(10_000);
  return m;
}

beforeEach(() => void vi.useFakeTimers({ now: new Date('2026-12-28T20:00:00Z') }));
afterEach(() => void vi.useRealTimers());

describe('Envoyer une vidéo sur la télé', () => {
  it('se connecte, puis lance le film là où il en était', async () => {
    const { tele, journal, videos, etat } = monter();
    tele.connecter(salon, film);
    expect(etat()).toMatchObject({ connexion: 'en cours', appareil: salon });
    expect(journal).toEqual(['connecter c1']);
    tele.signaler({ type: 'connecte', appareil: salon, volume: 0.4 });
    await vi.advanceTimersByTimeAsync(0);
    expect(videos).toEqual([{ cle: 'film:veilleuse', adresse: 'http://exemple.test/movie/moi/secret/2.mp4', type: 'video/mp4', direct: false, depart: 600, vitesse: 1, titre: 'La Veilleuse', sousTitre: undefined, image: 'http://img.test/v.jpg' }]);
    expect(etat()).toMatchObject({ connexion: 'faite', phase: 'chargement', joue: true, position: 600, volume: 0.4 });
    tele.signaler({ type: 'etat', etat: 'joue' });
    expect(etat()).toMatchObject({ phase: 'lecture', joue: true });
  });

  it('sur une télé déjà connectée, une autre vidéo remplace la première', async () => {
    const { tele, videos, notes, etat } = await regarder(film);
    tele.signaler({ type: 'temps', position: 900, duree: 6000 });
    tele.envoyer(chaine);
    expect(videos.at(-1)).toMatchObject({ adresse: 'http://exemple.test/live/moi/secret/1001.m3u8', type: 'application/x-mpegurl', direct: true, depart: 0 });
    expect(notes.at(-1)).toEqual(['film:veilleuse', 900, 6000]);
    expect(etat()).toMatchObject({ media: { titre: 'Une' }, position: 0, duree: 0 });
  });

  it('un format refusé par la télé : essaie l’autre version, puis le dit', async () => {
    const { tele, journal, etat } = await regarder(film);
    // À langue égale, le MP4 passe avant le MKV, moins bien lu par les télés.
    expect(journal.at(-1)).toBe('charger http://exemple.test/movie/moi/secret/2.mp4');
    tele.signaler({ type: 'erreur' });
    expect(journal.at(-1)).toBe('charger http://exemple.test/movie/moi/secret/1.mkv');
    tele.signaler({ type: 'erreur' }); // le même échec, répété
    expect(etat().phase).toBe('chargement');
    await vi.advanceTimersByTimeAsync(3000);
    tele.signaler({ type: 'erreur' });
    expect(etat()).toMatchObject({ phase: 'panne', joue: false, panne: { titre: 'La télé n’a pas réussi à lire ce film' } });
  });

  it('ignore la position de la vidéo d’avant pendant le changement', async () => {
    const { tele, etat } = await regarder(film);
    tele.signaler({ type: 'temps', position: 900, duree: 6000 });
    tele.envoyer(episode(1));
    tele.signaler({ type: 'temps', position: 901, duree: 6000 });
    expect(etat()).toMatchObject({ position: 0, duree: 0 });
    tele.signaler({ type: 'temps', position: 1, duree: 2700 });
    expect(etat()).toMatchObject({ position: 1, duree: 2700 });
  });

  it('un flux que les Chromecast ne savent pas lire n’est même pas envoyé', async () => {
    const { tele, videos, etat } = monter();
    tele.connecter(salon, { ...chaine, versions: [{ source: 'x', adresse: 'rtmp://flux.test/une' }] });
    tele.signaler({ type: 'connecte', appareil: salon, volume: 1 });
    await vi.advanceTimersByTimeAsync(0);
    expect(videos).toEqual([]);
    expect(etat()).toMatchObject({ phase: 'panne', panne: { definitive: true } });
  });

  it('une adresse mal écrite dans la liste ne bloque pas les autres', async () => {
    const m = monter();
    m.tele.connecter(salon, { ...film, versions: [{ source: 'x', adresse: 'http://[mal/1.mp4' }, { source: 'x', adresse: 'http://flux.test/2.mp4' }] });
    m.tele.signaler({ type: 'connecte', appareil: salon, volume: 0.4 });
    await vi.advanceTimersByTimeAsync(0);
    expect(m.videos.map((v) => v.adresse)).toEqual(['http://flux.test/2.mp4']);
  });

  it('réessayer repart de la première version, au même endroit', async () => {
    const { tele, videos } = await regarder(film);
    tele.signaler({ type: 'temps', position: 1200, duree: 6000 });
    tele.signaler({ type: 'erreur' });
    await vi.advanceTimersByTimeAsync(3000);
    tele.signaler({ type: 'erreur' });
    tele.reessayer();
    expect(videos.at(-1)).toMatchObject({ adresse: 'http://exemple.test/movie/moi/secret/2.mp4', depart: 1200 });
  });
});

describe('La télécommande', () => {
  it('pause, reprise, saut et volume', async () => {
    const { tele, journal, etat } = await regarder(film);
    tele.signaler({ type: 'temps', position: 700, duree: 6000 });
    journal.length = 0;
    tele.basculer();
    tele.basculer();
    tele.sauter(10);
    tele.regler(0.7);
    expect(journal).toEqual(['pause', 'lire', 'aller 710', 'volume 0.7']);
    expect(etat()).toMatchObject({ joue: true, position: 710, volume: 0.7 });
  });

  it('après un saut, une ancienne position ne fait pas reculer la barre', async () => {
    const { tele, etat } = await regarder(film);
    tele.signaler({ type: 'temps', position: 700, duree: 6000 });
    tele.aller(3000);
    tele.signaler({ type: 'temps', position: 701, duree: 6000 });
    expect(etat().position).toBe(3000);
    tele.signaler({ type: 'temps', position: 3001, duree: 6000 });
    expect(etat().position).toBe(3001);
  });

  it('reculer après la fin relance le film à cet endroit', async () => {
    const { tele, videos, journal, etat } = await regarder(film);
    tele.signaler({ type: 'temps', position: 5990, duree: 6000 });
    tele.signaler({ type: 'fin' });
    journal.length = 0;
    tele.sauter(-10);
    expect(videos.at(-1)).toMatchObject({ cle: 'film:veilleuse', depart: 5990 });
    expect(journal.some((l) => l.startsWith('aller'))).toBe(false);
    expect(etat()).toMatchObject({ phase: 'chargement', position: 5990 });
  });

  it('avancer après la fin ne relance rien', async () => {
    const { tele, videos } = await regarder(film);
    tele.signaler({ type: 'temps', position: 5990, duree: 6000 });
    tele.signaler({ type: 'fin' });
    tele.sauter(10);
    expect(videos).toHaveLength(1);
  });

  it('suit ce que fait une autre télécommande', async () => {
    const { tele, etat } = await regarder(film);
    tele.signaler({ type: 'etat', etat: 'pause' });
    expect(etat().joue).toBe(false);
    tele.signaler({ type: 'volume', volume: 0.1 });
    expect(etat().volume).toBe(0.1);
  });

  it('choisit la langue et les sous-titres ensemble', async () => {
    const { tele, journal, etat } = await regarder(film);
    tele.signaler({ type: 'pistes', audio: [{ cle: '1', nom: 'Français', langue: 'fr', active: true }, { cle: '2', nom: 'Anglais', langue: 'en', active: false }], sousTitres: [{ cle: '3', nom: 'Français', langue: 'fr', active: false }] });
    tele.choisirSousTitre('3');
    tele.choisirAudio('2');
    expect(journal.slice(-2)).toEqual(['pistes 1+3', 'pistes 2+3']);
    tele.choisirSousTitre(undefined);
    expect(journal.at(-1)).toBe('pistes 2');
    expect(etat().sousTitres[0]?.active).toBe(false);
  });
});

describe('Reprise et épisode suivant', () => {
  it('note où l’on en est pendant la lecture, à la pause et en partant', async () => {
    const { tele, notes } = await regarder(film);
    for (let i = 1; i <= 12; i++) {
      await vi.advanceTimersByTimeAsync(1000);
      tele.signaler({ type: 'temps', position: 600 + i, duree: 6000 });
    }
    expect(notes.map((n) => n[1])).toEqual([601, 606, 611]);
    tele.basculer();
    expect(notes.at(-1)).toEqual(['film:veilleuse', 612, 6000]);
  });

  it('revenir sur l’iPhone : arrête la télé et rend la vidéo au même endroit', async () => {
    const { tele, journal, notes, etat } = await regarder(film);
    tele.signaler({ type: 'temps', position: 1500, duree: 6000 });
    expect(tele.quitter()).toMatchObject({ cle: 'film:veilleuse', depart: 1500 });
    expect(journal.at(-1)).toBe('quitter');
    expect(notes.at(-1)).toEqual(['film:veilleuse', 1500, 6000]);
    expect(etat()).toMatchObject({ connexion: 'aucune', media: undefined, phase: 'repos' });
  });

  it('enchaîne l’épisode suivant', async () => {
    const { tele, videos, notes } = await regarder(episode(1, 2));
    tele.signaler({ type: 'temps', position: 2690, duree: 2700 });
    tele.signaler({ type: 'fin' });
    expect(notes.at(-1)).toEqual(['serie:marees:1:1', 2700, 2700]);
    expect(videos.at(-1)).toMatchObject({ adresse: 'http://exemple.test/series/moi/secret/2.mp4', depart: 0 });
  });

  it('fin apprise en rouvrant l’appli bien plus tard : ne relance rien tout seul', async () => {
    const { tele, videos, etat } = await regarder(episode(1, 2));
    tele.signaler({ type: 'temps', position: 60, duree: 2700 });
    await vi.advanceTimersByTimeAsync(3600_000);
    tele.signaler({ type: 'fin' });
    expect(videos).toHaveLength(1);
    expect(etat()).toMatchObject({ phase: 'fin', joue: false });
    tele.suivant();
    expect(videos.at(-1)).toMatchObject({ adresse: 'http://exemple.test/series/moi/secret/2.mp4' });
  });
});

describe('Connexion', () => {
  it('télé éteinte ou refusée : le dit et revient au point de départ', async () => {
    const { tele, etat } = monter({ connecter: () => Promise.reject(new Error('refus')) });
    tele.connecter(salon, film);
    await vi.advanceTimersByTimeAsync(0);
    expect(etat()).toMatchObject({ connexion: 'aucune', echec: 'Salon ne répond pas', media: undefined });
  });

  it('une connexion qui n’aboutit pas ne tourne pas sans fin', async () => {
    const { tele, etat } = monter();
    tele.connecter(salon, film);
    await vi.advanceTimersByTimeAsync(30_000);
    expect(etat()).toMatchObject({ connexion: 'aucune', echec: 'Salon ne répond pas' });
  });

  it('coupure venue de la télé : garde la position et le signale', async () => {
    const { tele, notes, etat } = await regarder(film);
    tele.signaler({ type: 'temps', position: 2000, duree: 6000 });
    tele.signaler({ type: 'deconnecte' });
    expect(notes.at(-1)).toEqual(['film:veilleuse', 2000, 6000]);
    expect(etat()).toMatchObject({ connexion: 'aucune', media: undefined });
  });

  it('changer de télé : garde la position notée, et relance au même endroit', async () => {
    const chambre = { id: 'c2', nom: 'Chambre' };
    const { tele, journal, videos, notes, etat } = await regarder(film);
    tele.signaler({ type: 'temps', position: 742, duree: 6000 });
    notes.length = 0;
    tele.connecter(chambre, { ...film, depart: 742 });
    expect(notes).toEqual([['film:veilleuse', 742, 6000]]);
    expect(etat()).toMatchObject({ connexion: 'en cours', appareil: chambre });
    tele.signaler({ type: 'connecte', appareil: chambre, volume: 0.2 });
    await vi.advanceTimersByTimeAsync(0);
    expect(journal).toContain('connecter c2');
    expect(videos.at(-1)).toMatchObject({ cle: 'film:veilleuse', depart: 742 });
    expect(etat()).toMatchObject({ connexion: 'faite', appareil: chambre, volume: 0.2 });
  });

  it('au retour dans l’appli, retrouve le film que la télé passe déjà', async () => {
    const { tele, videos, etat } = monter();
    tele.signaler({ type: 'connecte', appareil: salon, volume: 0.4 });
    tele.signaler({ type: 'media', cle: 'film:veilleuse' });
    await vi.advanceTimersByTimeAsync(0);
    tele.signaler({ type: 'etat', etat: 'joue' });
    tele.signaler({ type: 'temps', position: 2400, duree: 6000 });
    expect(videos).toEqual([]);
    expect(etat()).toMatchObject({ connexion: 'faite', media: { titre: 'La Veilleuse' }, phase: 'lecture', position: 2400 });
  });
});

describe('Vitesse et version sur la télé', () => {
  it('change la vitesse, et la redonne telle qu’elle est si la télé refuse', async () => {
    const m = await regarder(film);
    m.tele.choisirVitesse(1.5);
    expect(m.etat().vitesse).toBe(1.5);
    m.tele.choisirVitesse(3);
    await Promise.resolve();
    await Promise.resolve();
    expect(m.etat().vitesse).toBe(1.5);
  });

  it('une autre version repart au même endroit, à la même vitesse', async () => {
    const m = await regarder(film);
    m.tele.choisirVitesse(1.25);
    m.tele.aller(900);
    const mp4 = film.versions[1];
    if (mp4) m.tele.changerVersion(mp4);
    expect(m.videos.at(-1)).toMatchObject({ depart: 900, vitesse: 1.25 });
    expect(m.videos.at(-1)?.adresse).toMatch(/2\.mp4$/);
  });
});
