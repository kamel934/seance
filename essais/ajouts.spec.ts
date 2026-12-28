/** Vitesse, favoris, « Ce soir », nouveaux épisodes, fiches TMDB et téléchargements. */
import type { Page } from '@playwright/test';
import { bouton, expect, onglet, position, revenirApres, seConnecter, test, titre, videoEnMarche } from './outils.ts';

const vu = (page: Page, nom: string | RegExp) => bouton(page, nom).filter({ visible: true }).first();
const reglage = (page: Page, cle: string) => page.evaluate((c) => localStorage.getItem(c) ?? '', cle);
const appuiLong = (page: Page, nom: string | RegExp) => vu(page, nom).click({ delay: 900 });

test('la vitesse et la version se changent pendant la lecture', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await page.goto('/film/la-veilleuse-2026');
  await vu(page, 'Lecture').click();
  await videoEnMarche(page);
  await vu(page, 'Vitesse et qualité').click();
  await vu(page, '1,5×').click();
  await expect.poll(() => page.evaluate(() => [...document.querySelectorAll('video')].some((v) => v.playbackRate === 1.5))).toBe(true);
  const avant = await position(page);
  await expect.poll(() => position(page)).toBeGreaterThan(avant + 1);
});

test('une chaîne devient favorite d’un appui long, et l’ordre se choisit', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await onglet(page, 'Direct').click();
  for (const nom of ['HEXA', 'UNE']) await appuiLong(page, nom);
  await expect.poll(async () => (JSON.parse(await reglage(page, 'preferences')) as { state: { chainesFavorites: string[] } }).state.chainesFavorites).toEqual(['FR:hexa', 'FR:une']);
  await vu(page, 'Favoris').click();
  await vu(page, 'Ranger').click();
  await expect(titre(page, 'Ranger mes chaînes')).toBeVisible();
  await vu(page, 'Monter UNE').click();
  await expect.poll(async () => (JSON.parse(await reglage(page, 'preferences')) as { state: { chainesFavorites: string[] } }).state.chainesFavorites).toEqual(['FR:une', 'FR:hexa']);
});

test('« Ce soir » montre la soirée et les matchs du jour', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await vu(page, 'Ce soir').click();
  await expect(titre(page, 'Ce soir')).toBeVisible();
  await expect(vu(page, /, UNE, /)).toBeVisible({ timeout: 15_000 });
  await page.getByText('Matchs du jour').click();
  await expect(vu(page, /^Marseille – Lyon, STADE, /)).toBeVisible({ timeout: 15_000 });
  await expect(page.getByText('Le débrief').filter({ visible: true })).toHaveCount(0);
});

test('un épisode arrivé dans une série suivie remonte sur l’accueil', async ({ page, fournisseur }) => {
  const maree = fournisseur.fournisseur.series.filter((s) => s.modele === 'maree');
  const ajouts = maree.map((s) => s.ajout);
  try {
    await seConnecter(page, fournisseur);
    await onglet(page, 'Séries').click();
    await vu(page, /^Les Marées/).click();
    await vu(page, 'Ajouter à ma liste').click();
    await expect.poll(() => reglage(page, 'suivis'), { timeout: 15_000 }).toContain('3:8');
    for (const s of maree) {
      s.enPlus = 1;
      s.ajout += 90 * 86_400;
    }
    await revenirApres(page, 13);
    await vu(page, 'Retour').click();
    await onglet(page, 'Accueil').click();
    await expect(titre(page, 'Nouveaux épisodes')).toBeVisible({ timeout: 25_000 });
    await vu(page, /^Les Marées, \d+, S3 É9/).click();
    await expect(vu(page, /^Saison 3|^Saison/)).toBeVisible();
  } finally {
    maree.forEach((s, i) => {
      delete s.enPlus;
      s.ajout = ajouts[i] ?? s.ajout;
    });
  }
});

/** Un faux TMDB, qui note ce qu’on lui demande. */
async function simulerTmdb(page: Page, image: string) {
  const demandes: string[] = [];
  await page.route('https://image.tmdb.org/**', (r) => r.fulfill({ status: 302, headers: { location: image } }));
  await page.route('https://www.themoviedb.org/**', (r) => r.abort());
  await page.route('https://api.themoviedb.org/**', (r) => {
    const u = new URL(r.request().url());
    const chemin = u.pathname.slice(2);
    demandes.push(`${chemin} ${u.searchParams.get('query') ?? ''}`.trim());
    const json = (corps: unknown, status = 200) => r.fulfill({ status, json: corps, headers: { 'access-control-allow-origin': '*' } });
    if (u.searchParams.get('api_key') !== 'a'.repeat(32)) return json({ status_code: 7 }, 401);
    if (chemin === '/configuration') return json({});
    if (chemin === '/search/movie') return json({ results: u.searchParams.get('query') === 'La Veilleuse' ? [{ id: 7, title: 'La Veilleuse', release_date: '2026-01-01' }] : [] });
    if (chemin === '/movie/7')
      return json({ overview: 'Le résumé de TMDB.', runtime: 106, genres: [{ name: 'Mystère' }], backdrop_path: '/f.jpg', poster_path: '/p.jpg', belongs_to_collection: { id: 3, name: 'La Veilleuse - Saga' }, credits: { cast: [{ id: 1, name: 'Nora Inventée', character: 'Judith', profile_path: '/n.jpg' }, { id: 2, name: 'Paul Fictif', character: 'Le gardien' }], crew: [] } });
    if (chemin === '/collection/3') return json({ parts: [{ id: 7, title: 'La Veilleuse', release_date: '2026-01-01' }, { id: 8, title: 'Périhélie', release_date: '2025-01-01' }] });
    return json({ results: [] });
  });
  return demandes;
}

test('avec une clé TMDB, la fiche montre acteurs, saga et résumé', async ({ page, fournisseur }) => {
  const demandes = await simulerTmdb(page, `${fournisseur.url}/images/w-phare.webp`);
  await seConnecter(page, fournisseur);
  expect(demandes).toEqual([]);
  await page.goto('/sources');
  const cle = page.getByLabel('Clé TMDB');
  await cle.fill('b'.repeat(32));
  await vu(page, 'Activer').click();
  await expect(page.getByText('TMDB ne reconnaît pas cette clé.')).toBeVisible();
  await cle.fill('a'.repeat(32));
  await vu(page, 'Activer').click();
  await expect(vu(page, 'Retirer la clé')).toBeVisible();
  await page.goto('/film/la-veilleuse-2026');
  await expect(page.getByText('Le résumé de TMDB.')).toBeVisible();
  await expect(page.getByLabel('Nora Inventée, dans le rôle de Judith')).toBeVisible();
  await expect(titre(page, 'La saga La Veilleuse')).toBeVisible();
  expect(demandes.some((d) => /adultes|xxx/i.test(d))).toBe(false);
});

test('un film gardé se lit quand le fournisseur ne répond plus', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await vu(page, /^La Veilleuse/).or(vu(page, 'Voir la fiche')).first().waitFor();
  await onglet(page, 'Films').click();
  await vu(page, /^La Veilleuse/).click();
  await vu(page, 'Télécharger').click();
  await expect(vu(page, 'Téléchargé')).toBeVisible({ timeout: 20_000 });
  fournisseur.pannes.add('/movie/');
  await vu(page, 'Lecture').click();
  await videoEnMarche(page);
  await vu(page, 'Fermer le lecteur').click();
  await vu(page, 'Téléchargé').click();
  await expect(titre(page, 'Téléchargements')).toBeVisible();
  page.on('dialog', (d) => void d.accept());
  await vu(page, /^Supprimer La Veilleuse/).click();
  await expect(page.getByText('Rien sur l’iPhone')).toBeVisible();
  expect(await reglage(page, 'telechargements')).not.toContain('secret');
});

test('un fournisseur qui refuse le téléchargement est expliqué', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await page.route('**/movie/**', (r) => r.fulfill({ status: 403, headers: { 'access-control-allow-origin': '*' } }));
  await page.goto('/film/la-veilleuse-2026');
  await vu(page, 'Télécharger').click();
  await vu(page, 'Échec').click({ timeout: 20_000 });
  await expect(page.getByText(/^Ton fournisseur refuse ce téléchargement/)).toBeVisible();
});
