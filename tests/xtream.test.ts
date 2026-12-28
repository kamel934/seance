import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { construireCatalogue, type Catalogue } from '@/domaine/catalogue';
import type { AccesXtream } from '@/domaine/source';
import { connecter, ficheFilm, ficheSerie, guideCourt, telechargerXtream } from '@/domaine/xtream';
import { demarrer } from '../faux-serveur/serveur';

let serveur: Awaited<ReturnType<typeof demarrer>>;
let acces: AccesXtream;
let catalogue: Catalogue;

beforeAll(async () => {
  serveur = await demarrer({ volume: 60 });
  acces = { genre: 'xtream', serveur: serveur.url, utilisateur: 'demo', motDePasse: 'secret' };
  catalogue = await construireCatalogue(await telechargerXtream(acces), 'maison');
});
afterAll(() => serveur.arreter());

describe('Se connecter à un compte Xtream', () => {
  it('donne la fin de l’abonnement, le nombre d’écrans et les formats du direct', async () => {
    expect(await connecter(acces)).toEqual({ fin: Date.UTC(2027, 2, 14, 12), connexions: 2, hls: true });
    expect(await connecter({ ...acces, utilisateur: 'sanshls' })).toMatchObject({ hls: false });
  });

  it.each([
    ['un mauvais mot de passe', { motDePasse: 'faux' }, 'identifiants'],
    ['un abonnement terminé', { utilisateur: 'expire' }, 'expire'],
    ['un serveur qui refuse l’accès', { utilisateur: 'bloque' }, 'refuse'],
    ['une adresse où rien ne répond', { serveur: 'http://127.0.0.1:9' }, 'injoignable'],
    ['une adresse qui n’est pas un serveur Xtream', { serveur: 'PAGE' }, 'illisible'],
  ])('explique %s', async (_, changement, code) => {
    const a = { ...acces, ...changement };
    if (a.serveur === 'PAGE') a.serveur = `${serveur.url}/inconnu`;
    await expect(connecter(a)).rejects.toMatchObject({ name: 'ErreurSource', code });
  });
});

describe('Charger un compte Xtream', () => {
  it('réunit les copies d’une même chaîne et ignore les lignes de décoration', () => {
    const une = catalogue.chaines[0];
    expect(une).toMatchObject({ nom: 'UNE', numero: 1, epg: 'une.fr', logo: `${serveur.url}/images/c-une.webp` });
    expect(une?.versions.map((v) => v.qualite)).toEqual(['4K', 'FHD', 'HD']);
    expect(catalogue.chaines.some((c) => c.nom.includes('#'))).toBe(false);
  });

  it('réunit les copies d’un même film, la version française d’abord', () => {
    const f = catalogue.films.find((x) => x.titre === 'Le Dernier Méridien');
    expect(f).toMatchObject({ annee: 2026, note: 8.1, ajout: Date.UTC(2026, 11, 1) });
    expect(f?.versions.map((v) => [v.qualite, v.langue, v.ext])).toEqual([
      ['4K', undefined, 'mkv'],
      ['FHD', undefined, 'mp4'],
      [undefined, undefined, 'mp4'],
      [undefined, 'VOST', 'mkv'],
    ]);
    expect(catalogue.films.filter((x) => x.titre === 'Le Dernier Méridien')).toHaveLength(1);
  });

  it('nettoie et réunit les catégories, et repère celles pour adultes', () => {
    const direct = catalogue.categories.filter((k) => k.genre === 'direct').map((k) => [k.nom, k.pays, k.reunies]);
    expect(direct.slice(0, 2)).toEqual([['Généralistes', 'FR', 2], ['Sport', 'FR', 2]]);
    expect(catalogue.categories.filter((k) => k.adulte).map((k) => k.genre)).toEqual(['direct', 'films']);
    expect(catalogue.films.filter((x) => x.adulte)).toHaveLength(1);
  });

  it('garde le reste quand une des listes tombe en panne', async () => {
    serveur.pannes.add('action=get_series');
    const brut = await telechargerXtream(acces);
    serveur.pannes.clear();
    expect([brut.chaines.length > 0, brut.films.length > 0, brut.series.length]).toEqual([true, true, 0]);
    expect(brut.manques).toEqual(['series']);
  });

  it('échoue clairement quand plus rien ne répond', async () => {
    serveur.pannes.add('player_api.php');
    serveur.pannes.add('action=');
    await expect(telechargerXtream(acces)).rejects.toMatchObject({ name: 'ErreurSource' });
    serveur.pannes.clear();
  });
});

describe('Ouvrir une fiche', () => {
  const versionDe = (titre: string) => catalogue.films.find((x) => x.titre === titre)?.versions[0]?.flux ?? '';

  it('complète un film : résumé, durée, équipe, grande image, bande-annonce', async () => {
    expect(await ficheFilm(acces, versionDe('Le Dernier Méridien'))).toEqual({
      resume: 'Une géographe traverse le désert pour retrouver la borne que son père n’a jamais fini de poser.',
      duree: 134 * 60,
      realisation: 'Solène Varga',
      avec: 'Nour Belkacem, Idris Calmel, Hugo Santerre',
      genres: ['Aventure', 'Drame'],
      fond: `${serveur.url}/images/w-desert.webp`,
      affiche: `${serveur.url}/images/a-desert.webp`,
      bandeAnnonce: 'aqz-KE-bpKQ',
      note: 8.1,
    });
  });

  it('accepte un film dont le fournisseur ne sait rien', async () => {
    const inconnu = serveur.fournisseur.films.find((x) => !x.modele);
    expect(await ficheFilm(acces, String(inconnu?.id))).toEqual({});
  });

  it('range les épisodes par saison, avec leur vrai titre', async () => {
    const s = catalogue.series.find((x) => x.titre === 'Les Marées');
    const fiche = await ficheSerie(acces, s?.versions[0]?.flux ?? '');
    expect(fiche.genres).toEqual(['Drame']);
    expect([...new Set(fiche.episodes.map((e) => e.saison))]).toEqual([1, 2, 3]);
    const premier = fiche.episodes[0];
    expect(premier).toMatchObject({ saison: 1, numero: 1, ext: 'mp4', image: expect.stringContaining('/images/e-') });
    expect(premier?.titre).toBeTruthy();
    expect(premier?.titre).not.toMatch(/S01|Marées|FR/);
    expect(premier?.duree).toBeGreaterThan(20 * 60);
  });

  it('laisse sans titre un épisode qui n’a que son numéro', async () => {
    const s = catalogue.series.find((x) => !x.affiche);
    const fiche = await ficheSerie(acces, s?.versions[0]?.flux ?? '');
    expect(fiche.episodes[0]).toMatchObject({ saison: 1, numero: 1 });
    expect(fiche.episodes[0]?.titre).toBeUndefined();
  });
});

describe('Demander le guide d’une chaîne', () => {
  it('donne les programmes en cours et à venir, à la suite', async () => {
    const flux = catalogue.chaines[0]?.versions[0]?.flux ?? '';
    const programmes = await guideCourt(acces, flux);
    expect(programmes.length).toBeGreaterThan(5);
    expect(programmes[0]?.debut).toBeLessThanOrEqual(Date.now());
    expect(programmes[0]?.fin).toBeGreaterThan(Date.now());
    expect(programmes[0]?.titre).toMatch(/^[^=]+$/);
    programmes.slice(1).forEach((p, i) => expect(p.debut).toBe(programmes[i]?.fin));
  });

  it('rend une liste vide pour une chaîne sans guide', async () => {
    const sans = catalogue.chaines.find((c) => !c.epg);
    expect(await guideCourt(acces, sans?.versions[0]?.flux ?? '')).toEqual([]);
  });
});
