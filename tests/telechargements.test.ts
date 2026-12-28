import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { Version } from '@/domaine/catalogue';
import type { Media } from '@/domaine/seance';
import { convient, creerTelechargements, direRefus, mediaGarde, REFUS, type Candidat, type Reponse, type Telechargement } from '@/domaine/telechargements';

const HD: Version = { source: 's', flux: '42', qualite: 'HD', ext: 'mp4' };
const media = (id: string): Media => ({ cle: `film:${id}`, genre: 'film', titre: id, versions: [HD], repere: { genre: 'film', id, titre: id } });

function monter({ reponses = {}, libre = 100e9 }: { reponses?: Record<string, Reponse>; libre?: number } = {}) {
  let liste: Telechargement[] = [];
  const fichiers = new Map<string, number>();
  const enRoute = new Map<string, { finir: (taille?: number) => void; couper: () => void; pause: () => void; avancer: (r: number, t: number) => void }>();
  const demandes: string[] = [];
  const g = creerTelechargements({
    lire: () => liste,
    ecrire: (l) => (liste = l),
    candidats: async (cle) => (cle === 'film:hls' ? [] : ['a', 'b'].map((n): Candidat => ({ adresse: `http://x/secret/${cle}/${n}`, ext: 'mp4', version: { ...HD, adresse: 'http://x/secret', qualite: n === 'a' ? 'HD' : 'SD' } }))),
    sonder: async (c) => reponses[c.adresse.slice(-1)] ?? { code: 206, type: 'video/mp4', taille: 1000 },
    magasin: {
      lancer: (f, c, avancer) =>
        new Promise((ok, non) => {
          demandes.push(c.adresse);
          enRoute.set(f, { finir: (t = 1000) => (fichiers.set(f, t), ok('fini')), couper: () => non(new Error('coupé')), pause: () => ok('pause'), avancer });
        }),
      pause: (f) => enRoute.get(f)?.pause(),
      effacer: (f) => void fichiers.delete(f),
      taille: (f) => fichiers.get(f) ?? 0,
      libre: () => libre,
    },
  });
  const t = (id: string) => liste.find((x) => x.cle === `film:${id}`);
  const route = (id: string) => enRoute.get(t(id)?.fichier ?? '');
  return { g, t, route, demandes, fichiers, liste: () => liste, mettre: (l: Telechargement[]) => (liste = l) };
}
const laisser = () => vi.advanceTimersByTimeAsync(1);
beforeEach(() => void vi.useFakeTimers({ now: 1_000_000 }));

describe('Le fournisseur autorise-t-il le téléchargement ?', () => {
  it.each([
    [{ code: 206, type: 'video/mp4' }, undefined],
    [{ code: 200, type: 'application/octet-stream' }, undefined],
    [{ code: 200, type: 'text/html; charset=utf-8' }, REFUS.interdit],
    [{ code: 403 }, REFUS.interdit],
    [{ code: 404 }, REFUS.absent],
    [{ code: 0 }, REFUS.muet],
    [{ code: 502 }, REFUS.muet],
  ])('%o', (r, attendu) => expect(direRefus(r)).toBe(attendu));

  it('essaie une autre version avant de renoncer', async () => {
    const m = monter({ reponses: { a: { code: 403 } } });
    m.g.ajouter(media('un'), HD);
    await laisser();
    expect(m.demandes).toEqual(['http://x/secret/film:un/b']);
    expect(m.t('un')?.version.qualite).toBe('SD');
  });
  it('puis l’explique', async () => {
    const m = monter({ reponses: { a: { code: 403 }, b: { code: 403 } } });
    m.g.ajouter(media('un'), HD);
    m.g.ajouter(media('hls'), HD);
    await laisser();
    expect(m.t('un')).toMatchObject({ etat: 'echec', erreur: REFUS.interdit });
    expect(m.t('hls')).toMatchObject({ etat: 'echec', erreur: REFUS.format });
    expect(m.demandes).toEqual([]);
  });
});

describe('La file', () => {
  it('un seul à la fois, dans l’ordre', async () => {
    const m = monter();
    m.g.ajouter(media('un'), HD);
    m.g.ajouter(media('deux'), HD);
    m.g.ajouter(media('un'), HD);
    await laisser();
    expect(m.liste().map((t) => t.etat)).toEqual(['cours', 'attente']);
    m.route('un')?.avancer(300, 1000);
    expect(m.t('un')?.recu).toBe(300);
    m.route('un')?.finir();
    await laisser();
    expect(m.liste().map((t) => t.etat)).toEqual(['fini', 'cours']);
  });
  it('ne garde jamais une adresse, qui contient les codes', async () => {
    const m = monter();
    m.g.ajouter(media('un'), { ...HD, adresse: 'http://x/secret' });
    await laisser();
    expect(JSON.stringify(m.liste())).not.toContain('secret');
  });
  it('met en pause, passe au suivant, puis reprend', async () => {
    const m = monter();
    m.g.ajouter(media('un'), HD);
    m.g.ajouter(media('deux'), HD);
    await laisser();
    m.g.pause('film:un');
    await laisser();
    expect(m.liste().map((t) => t.etat)).toEqual(['pause', 'cours']);
    m.g.reprendre('film:un');
    m.route('deux')?.finir();
    await laisser();
    expect(m.t('un')?.etat).toBe('cours');
  });
  it('supprimé pendant le transfert, il ne revient pas', async () => {
    const m = monter();
    m.g.ajouter(media('un'), HD);
    await laisser();
    const r = m.route('un');
    m.g.retirer('film:un');
    r?.avancer(10, 1000);
    r?.couper();
    await laisser();
    expect(m.liste()).toEqual([]);
  });
  it('une coupure, ou un fichier trop court, n’est pas une réussite', async () => {
    const m = monter();
    m.g.ajouter(media('un'), HD);
    m.g.ajouter(media('deux'), HD);
    await laisser();
    m.route('un')?.couper();
    await laisser();
    m.route('deux')?.finir(400);
    await laisser();
    expect(m.liste().map((t) => t.erreur)).toEqual([REFUS.coupe, REFUS.coupe]);
  });
  it('vérifie la place avant de commencer', async () => {
    const m = monter({ libre: 400e6 });
    m.g.ajouter(media('un'), HD);
    await laisser();
    expect(m.t('un')?.erreur).toBe(REFUS.place);
  });
  it('après un redémarrage, rien ne repart tout seul', async () => {
    const m = monter();
    m.g.ajouter(media('un'), HD);
    m.g.ajouter(media('deux'), HD);
    await laisser();
    const parti = { ...(m.t('deux') as Telechargement), etat: 'fini' as const };
    m.mettre([m.t('un') as Telechargement, parti]);
    m.g.ouvrir();
    expect(m.liste().map((t) => [t.etat, t.erreur])).toEqual([['pause', undefined], ['echec', REFUS.efface]]);
  });
});

describe('Lire un titre gardé', () => {
  const garde = (numero: number, etat: Telechargement['etat'] = 'fini'): Telechargement => ({ cle: `serie:m:1:${numero}`, repere: { genre: 'episode', id: 'm', titre: 'M', saison: 1, numero }, version: HD, ext: 'mp4', fichier: `${numero}`, recu: 1, total: 1, etat, date: 0 });
  it('enchaîne sur l’épisode gardé suivant', () => {
    const tous = [garde(4), garde(1), garde(2, 'cours'), garde(3)];
    expect(mediaGarde(garde(1), tous, 60)).toMatchObject({ cle: 'serie:m:1:1', depart: 60, suivant: { numero: 3 } });
    expect(mediaGarde(garde(4), tous, 0).suivant).toBeUndefined();
  });
  it('sauf si une autre version a été choisie', () => {
    expect(convient(garde(1), undefined)).toBe(true);
    expect(convient(garde(1), { ...HD, qualite: '4K' })).toBe(false);
    expect(convient(garde(1, 'pause'), undefined)).toBe(false);
  });
});
