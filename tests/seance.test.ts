import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { Essai } from '@/domaine/lecture';
import { creerSeance, type EtatLecture, type Media, type Pilote, memeLecture } from '@/domaine/seance';

const essai = (nom: string, moteur: Essai['moteur'] = 'apple'): Essai => ({ adresse: `http://exemple.test/${nom}`, moteur, hls: false, version: { source: 'x' } });
const FILM: Media = { cle: 'film:1', genre: 'film', titre: 'Le Phare', versions: [] };
const CHAINE: Media = { cle: 'direct:1', genre: 'direct', titre: 'Une', versions: [] };

function monter(liste: Essai[], { code = 200, langues = {} }: { code?: number; langues?: { audio?: string; textes?: string | null } } = {}) {
  const ordres: string[] = [];
  const notes: [string, number, number][] = [];
  let etat!: EtatLecture;
  const pilote = (nom: string): Pilote => ({
    charger: (e, depart) => void ordres.push(`${nom} charge ${e.adresse.split('/').pop()}${depart ? ` à ${depart}` : ''}`),
    lire: () => void ordres.push(`${nom} lit`),
    pause: () => void ordres.push(`${nom} pause`),
    aller: (t) => void ordres.push(`${nom} va à ${t}`),
    audio: (c) => void ordres.push(`${nom} audio ${c}`),
    sousTitre: (c) => void ordres.push(`${nom} texte ${c ?? 'aucun'}`),
    muet: (m) => void ordres.push(`${nom} ${m ? 'muet' : 'son'}`),
    vitesse: (v) => void ordres.push(`${nom} vitesse ${v}`),
    image: (t) => void ordres.push(`${nom} image ${t?.hauteur ?? 'auto'}`),
    vider: () => void ordres.push(`${nom} vide`),
  });
  const pilotes = { apple: pilote('apple'), vlc: pilote('vlc') };
  const seance = creerSeance({
    pilote: (m) => pilotes[m],
    essais: () => liste,
    sonder: () => Promise.resolve(code),
    publier: (e) => void (etat = e),
    noter: (m, position, duree) => void notes.push([m.cle, position, duree]),
    langues: () => langues,
  });
  /** L’image avance normalement pendant tant de secondes. */
  const jouer = async (secondes: number, duree = 7200) => {
    for (let i = 0; i < secondes; i++) {
      await vi.advanceTimersByTimeAsync(1000);
      seance.signaler({ type: 'temps', position: (etat.position ?? 0) + 1, charge: etat.position + 20, duree });
    }
  };
  return { seance, ordres, notes, jouer, voir: () => etat };
}

beforeEach(() => void vi.useFakeTimers({ now: new Date(2026, 11, 28, 20, 47) }));
afterEach(() => void vi.useRealTimers());

describe('Ouvrir une vidéo', () => {
  it('charge le premier essai à l’endroit où l’on s’était arrêté, puis suit la lecture', async () => {
    const s = monter([essai('a')]);
    s.seance.ouvrir({ ...FILM, depart: 1200 });
    expect(s.ordres).toContain('apple charge a à 1200');
    expect(s.voir()).toMatchObject({ phase: 'chargement', joue: true, position: 1200 });
    s.seance.signaler({ type: 'pret' });
    await s.jouer(2);
    expect(s.voir()).toMatchObject({ phase: 'lecture', position: 1202, duree: 7200 });
  });

  it('note la position toutes les cinq secondes, à la pause et à la fermeture', async () => {
    const s = monter([essai('a')]);
    s.seance.ouvrir(FILM);
    s.seance.signaler({ type: 'pret' });
    await s.jouer(12);
    expect(s.notes.map((n) => n[1])).toEqual([5, 10]);
    s.seance.basculer();
    expect(s.notes.at(-1)).toEqual(['film:1', 12, 7200]);
    s.seance.fermer();
    expect(s.voir().media).toBeUndefined();
    expect(s.ordres.at(-1)).toBe('apple vide');
  });

  it('ne note rien tant qu’aucune image n’est passée', () => {
    const s = monter([essai('a')]);
    s.seance.ouvrir({ ...FILM, depart: 900 });
    s.seance.fermer();
    expect(s.notes).toEqual([]);
  });

  it('ouvrir une autre vidéo note la première et oublie ses signaux', async () => {
    const s = monter([essai('a')]);
    s.seance.ouvrir(FILM);
    s.seance.signaler({ type: 'pret' });
    await s.jouer(7);
    s.seance.ouvrir(CHAINE, { muet: true });
    expect(s.notes.at(-1)).toEqual(['film:1', 7, 7200]);
    expect(s.voir()).toMatchObject({ media: { cle: 'direct:1' }, position: 0, muet: true, phase: 'chargement' });
    expect(s.ordres).toContain('apple muet');
  });
});

describe('Quand ça ne marche pas', () => {
  it('passe à l’essai suivant, au même endroit et avec l’autre lecteur', async () => {
    const s = monter([essai('a'), essai('b', 'vlc')]);
    s.seance.ouvrir({ ...FILM, depart: 60 });
    s.seance.signaler({ type: 'erreur' });
    await vi.advanceTimersByTimeAsync(10);
    expect(s.ordres.filter((o) => /vide|charge/.test(o))).toEqual(['apple charge a à 60', 'apple vide', 'vlc charge b à 60']);
    expect(s.voir()).toMatchObject({ essai: { moteur: 'vlc' }, phase: 'chargement' });
  });

  it('sans autre essai, explique la panne avec la réponse du serveur', async () => {
    const s = monter([essai('a')], { code: 404 });
    s.seance.ouvrir(FILM);
    s.seance.signaler({ type: 'erreur' });
    await vi.advanceTimersByTimeAsync(10);
    expect(s.voir()).toMatchObject({ phase: 'panne', joue: false, panne: { titre: 'Ce film n’est plus sur le serveur' } });
    s.seance.reessayer();
    expect(s.voir()).toMatchObject({ phase: 'chargement', joue: true, panne: undefined });
  });

  it('un format que ce lecteur ne connaît pas est nommé', async () => {
    const s = monter([]);
    s.seance.ouvrir({ ...FILM, versions: [{ source: 'x', flux: '1', ext: 'mkv' }] });
    await vi.advanceTimersByTimeAsync(10);
    expect(s.voir().panne).toMatchObject({ titre: 'Fichier MKV', definitive: true });
  });

  it('un direct qui marchait est relancé tout seul', async () => {
    const s = monter([essai('a')]);
    s.seance.ouvrir(CHAINE);
    s.seance.signaler({ type: 'pret' });
    await s.jouer(3);
    s.ordres.length = 0;
    s.seance.signaler({ type: 'fin' }); // le serveur a coupé
    expect(s.voir()).toMatchObject({ phase: 'chargement', joue: true });
    await vi.advanceTimersByTimeAsync(400);
    expect(s.ordres).toEqual([]);
    await vi.advanceTimersByTimeAsync(200);
    expect(s.ordres).toContain('apple charge a');
  });

  it('une image figée quinze secondes compte comme une panne', async () => {
    const s = monter([essai('a'), essai('b')]);
    s.seance.ouvrir(CHAINE);
    await vi.advanceTimersByTimeAsync(14_000);
    expect(s.voir().essai?.adresse).toContain('/a');
    await vi.advanceTimersByTimeAsync(3_000);
    expect(s.voir().essai?.adresse).toContain('/b');
  });

  it('en pause, ou de retour après une veille, rien n’est figé', async () => {
    const s = monter([essai('a'), essai('b')]);
    s.seance.ouvrir(CHAINE);
    s.seance.signaler({ type: 'pret' });
    await s.jouer(3);
    s.seance.basculer();
    await vi.advanceTimersByTimeAsync(60_000);
    expect(s.voir()).toMatchObject({ joue: false, essai: { adresse: 'http://exemple.test/a' } });
    s.seance.basculer();
    vi.setSystemTime(Date.now() + 3600_000); // l’appli dormait
    await vi.advanceTimersByTimeAsync(3_000);
    expect(s.voir().essai?.adresse).toContain('/a');
  });
});

describe('Commander la lecture', () => {
  it('avance, recule et reste dans la vidéo', async () => {
    const s = monter([essai('a')]);
    s.seance.ouvrir(FILM);
    s.seance.signaler({ type: 'pret' });
    await s.jouer(5, 100);
    s.seance.sauter(10);
    expect(s.voir().position).toBe(15);
    s.seance.sauter(-60);
    expect(s.voir().position).toBe(0);
    s.seance.aller(500);
    expect(s.voir().position).toBe(100);
    expect(s.ordres.filter((o) => o.includes('va à'))).toEqual(['apple va à 15', 'apple va à 0', 'apple va à 100']);
  });

  it('après un saut, une position en retard ne fait pas reculer le curseur', async () => {
    const s = monter([essai('a')]);
    s.seance.ouvrir(FILM);
    s.seance.signaler({ type: 'pret' });
    await s.jouer(5);
    s.seance.aller(3000);
    s.seance.signaler({ type: 'temps', position: 5.4, charge: 30, duree: 7200 });
    expect(s.voir().position).toBe(3000);
    s.seance.signaler({ type: 'temps', position: 3000.5, charge: 3010, duree: 7200 });
    expect(s.voir().position).toBe(3000.5);
  });

  it('suit une pause venue de l’écran verrouillé', async () => {
    const s = monter([essai('a')]);
    s.seance.ouvrir(FILM);
    s.seance.signaler({ type: 'pret' });
    await s.jouer(3);
    s.seance.signaler({ type: 'joue', oui: false });
    expect(s.voir().joue).toBe(false);
    s.seance.signaler({ type: 'joue', oui: true });
    expect(s.voir().joue).toBe(true);
  });

  it('à la fin d’un film, le note comme vu ; toucher lecture le recommence', async () => {
    const s = monter([essai('a')]);
    s.seance.ouvrir(FILM);
    s.seance.signaler({ type: 'pret' });
    await s.jouer(3, 100);
    s.seance.signaler({ type: 'fin' });
    expect(s.voir()).toMatchObject({ phase: 'fin', joue: false, position: 100 });
    expect(s.notes.at(-1)).toEqual(['film:1', 100, 100]);
    s.seance.basculer();
    expect(s.voir()).toMatchObject({ phase: 'chargement', joue: true, position: 0 });
  });

  it('revenir au direct recharge la chaîne', async () => {
    const s = monter([essai('a')]);
    s.seance.ouvrir(CHAINE);
    s.seance.signaler({ type: 'pret' });
    await s.jouer(3);
    s.seance.basculer();
    s.ordres.length = 0;
    s.seance.versDirect();
    expect(s.ordres).toContain('apple charge a');
    expect(s.voir()).toMatchObject({ joue: true, phase: 'chargement' });
  });
});

describe('Langues', () => {
  const pistes = {
    type: 'pistes',
    audio: [{ cle: '1', nom: 'Anglais', langue: 'en', active: true }, { cle: '2', nom: 'Français', langue: 'fre', active: false }],
    sousTitres: [{ cle: '7', nom: 'Français', langue: 'fr', active: false }],
  } as const;

  it('remet les langues choisies la dernière fois', () => {
    const s = monter([essai('a')], { langues: { audio: 'fr', textes: 'fra' } });
    s.seance.ouvrir(FILM);
    s.seance.signaler({ ...pistes, audio: [...pistes.audio], sousTitres: [...pistes.sousTitres] });
    expect(s.ordres.slice(-2)).toEqual(['apple audio 2', 'apple texte 7']);
  });

  it('ne force rien quand rien n’a été choisi, et une seule fois sinon', () => {
    const s = monter([essai('a')]);
    s.seance.ouvrir(FILM);
    s.seance.signaler({ ...pistes, audio: [...pistes.audio], sousTitres: [...pistes.sousTitres] });
    expect(s.ordres.filter((o) => /audio|texte/.test(o))).toEqual([]);
    expect(s.voir().audio).toHaveLength(2);

    const t = monter([essai('a')], { langues: { audio: 'fr' } });
    t.seance.ouvrir(FILM);
    for (let i = 0; i < 3; i++) t.seance.signaler({ ...pistes, audio: [...pistes.audio], sousTitres: [...pistes.sousTitres] });
    expect(t.ordres.filter((o) => o.includes('audio'))).toHaveLength(1);
  });
});

describe('Savoir si une vidéo passe déjà', () => {
  const vf = { source: 'x', flux: '1', ext: 'mp4', langue: 'VF' as const };
  const vost = { source: 'x', flux: '2', ext: 'mp4', langue: 'VOST' as const };
  const film = { cle: 'film:x', genre: 'film' as const, titre: 'X', versions: [vf, vost] };

  it('même film, même version : oui ; une autre version a été choisie entre-temps : non', () => {
    expect(memeLecture(film, { ...film })).toBe(true);
    expect(memeLecture({ ...film, choisie: vf }, { ...film, choisie: { ...vf } })).toBe(true);
    expect(memeLecture(film, { ...film, choisie: vost })).toBe(false);
    expect(memeLecture({ ...film, cle: 'film:y' }, film)).toBe(false);
    expect(memeLecture(undefined, film)).toBe(false);
  });
});

describe('Vitesse, définition et version', () => {
  const episode = (numero: number, id = 'marees'): Media => ({ cle: `serie:${id}:1:${numero}`, genre: 'episode', titre: 'Les Marées', versions: [], repere: { genre: 'episode', id, titre: 'Les Marées', saison: 1, numero } });

  it('la vitesse suit les épisodes d’une série, puis redevient normale', () => {
    const s = monter([essai('a')]);
    s.seance.ouvrir(episode(1));
    s.seance.choisirVitesse(1.5);
    expect(s.ordres.at(-1)).toBe('apple vitesse 1.5');
    s.seance.ouvrir(episode(2));
    expect(s.voir().vitesse).toBe(1.5);
    s.seance.ouvrir(episode(1, 'canaux'));
    expect(s.voir().vitesse).toBe(1);
  });

  it('un direct ne change pas de vitesse', () => {
    const s = monter([essai('a')]);
    s.seance.ouvrir(CHAINE);
    s.seance.choisirVitesse(2);
    expect(s.voir().vitesse).toBe(1);
  });

  it('retient les définitions annoncées et celle à ne pas dépasser', () => {
    const s = monter([essai('a')]);
    const [grande, petite] = [{ largeur: 1920, hauteur: 1080 }, { largeur: 1280, hauteur: 720 }];
    s.seance.ouvrir(FILM);
    s.seance.signaler({ type: 'images', images: [grande, petite], image: grande });
    s.seance.choisirImage(petite);
    expect(s.voir()).toMatchObject({ images: [grande, petite], imageMax: petite });
    expect(s.ordres.at(-1)).toBe('apple image 720');
  });

  it('changer de version reprend au même endroit, à la même vitesse', async () => {
    const s = monter([essai('a')]);
    const quatreK = { source: 'x', flux: '9', qualite: '4K' as const };
    s.seance.ouvrir(FILM);
    s.seance.signaler({ type: 'pret' });
    s.seance.choisirVitesse(1.25);
    await s.jouer(300);
    s.seance.changerVersion(quatreK);
    expect(s.voir()).toMatchObject({ media: { choisie: quatreK }, position: 300, vitesse: 1.25 });
    expect(s.ordres.at(-1)).toBe('apple charge a à 300');
  });
});
