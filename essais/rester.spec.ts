/** Une appli qui reste ouverte des jours, un serveur capricieux : rien ne doit disparaître ni vieillir. */
import { poserChromecast } from './chromecast.ts';
import { bouton, expect, onglet, revenirApres, seConnecter, test, titre, videoEnMarche } from './outils.ts';

test('au retour dans l’appli le lendemain, le catalogue et l’abonnement sont redemandés', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await expect.poll(() => fournisseur.journal.filter((x) => x.includes('action=get_series')).length).toBeGreaterThan(0);
  fournisseur.compte.fin = Date.UTC(2028, 5, 20, 12) / 1000;
  fournisseur.journal.length = 0;
  await revenirApres(page, 1);
  await page.waitForTimeout(500);
  expect(fournisseur.journal.filter((x) => x.includes('get_vod_streams'))).toHaveLength(0);
  await revenirApres(page, 24);
  await expect.poll(() => fournisseur.journal.filter((x) => x.includes('get_vod_streams')).length).toBe(1);
  await page.goto('/sources');
  await expect(page.getByText(/20 juin 2028/).first()).toBeVisible();
});

test('la liste des films en panne pendant une actualisation : les films d’avant restent', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  fournisseur.pannes.add('get_vod_streams');
  fournisseur.journal.length = 0;
  await revenirApres(page, 24);
  await expect.poll(() => fournisseur.journal.some((x) => x.includes('action=get_series&') || x.endsWith('action=get_series'))).toBe(true);
  await page.waitForTimeout(1_000);
  await onglet(page, 'Films').click();
  await expect(bouton(page, /^La Veilleuse/).filter({ visible: true }).first()).toBeVisible();
  await page.reload();
  await expect(bouton(page, /^La Veilleuse/).filter({ visible: true }).first()).toBeVisible();
});

test('le trousseau refuse de répondre au lancement : la source revient ensuite toute seule', async ({ page, fournisseur }) => {
  await page.addInitScript(() => {
    const lire = Storage.prototype.getItem;
    Storage.prototype.getItem = function (cle: string) {
      if (cle.startsWith('source.') && lire.call(sessionStorage, 'verrou')) throw new Error('trousseau verrouillé');
      return lire.call(this, cle);
    };
  });
  await seConnecter(page, fournisseur);
  await page.evaluate(() => sessionStorage.setItem('verrou', 'oui'));
  await page.reload();
  await expect(bouton(page, 'Se connecter')).toBeVisible();
  await page.evaluate(() => sessionStorage.removeItem('verrou'));
  await revenirApres(page, 0);
  await expect(titre(page, 'Nouveaux films')).toBeVisible();
  await page.reload();
  await expect(titre(page, 'Nouveaux films')).toBeVisible();
});

test('un rappel vers une chaîne disparue n’empêche pas l’aperçu de démarrer', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await page.goto('/direct?chaine=FR:disparue');
  await videoEnMarche(page);
});

test('le film continue quand le fournisseur le renomme pendant qu’on le regarde', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await page.goto('/film/la-veilleuse-2026');
  await bouton(page, 'Lecture').filter({ visible: true }).click();
  await videoEnMarche(page);
  const copies = fournisseur.fournisseur.films.filter((f) => /la veilleuse/i.test(f.nom));
  const noms = copies.map((f) => f.nom);
  try {
    copies.forEach((f) => (f.nom = f.nom.replace(/la veilleuse/i, 'Autre titre')));
    fournisseur.journal.length = 0;
    await revenirApres(page, 24);
    await expect.poll(() => fournisseur.journal.some((x) => x.includes('action=get_series'))).toBe(true);
    await page.waitForTimeout(1_500);
    await expect(page.getByText(/plus dans tes sources/).filter({ visible: true })).toHaveCount(0);
    await videoEnMarche(page, 3);
  } finally {
    copies.forEach((f, i) => (f.nom = noms[i] ?? f.nom));
  }
});

test('une série déjà ouverte redemande ses épisodes après une actualisation', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  const ouvrir = async () => {
    await onglet(page, 'Séries').click();
    await bouton(page, /^Les Marées/).filter({ visible: true }).first().click();
    await expect(page.getByText(/^1\. /).filter({ visible: true }).first()).toBeVisible();
  };
  await ouvrir();
  await bouton(page, 'Retour').filter({ visible: true }).last().click();
  await expect(titre(page, 'Séries')).toBeVisible();
  fournisseur.journal.length = 0;
  await revenirApres(page, 24);
  await expect.poll(() => fournisseur.journal.some((x) => x.endsWith('action=get_series'))).toBe(true);
  await page.waitForTimeout(1_000);
  const demandes = () => fournisseur.journal.filter((x) => x.includes('get_series_info')).length;
  const avant = demandes();
  await ouvrir();
  await expect.poll(demandes).toBeGreaterThan(avant);
});

test('le guide des chaînes à l’écran se renouvelle sans qu’on y touche', async ({ page, fournisseur }) => {
  test.setTimeout(60_000);
  await seConnecter(page, fournisseur);
  await onglet(page, 'Direct').click();
  await videoEnMarche(page);
  const demandes = () => new Set(fournisseur.journal.filter((x) => x.includes('get_short_epg')).map((x) => /stream_id=(\d+)/.exec(x)?.[1])).size;
  await expect.poll(demandes).toBeGreaterThan(3);
  await page.waitForTimeout(500);
  fournisseur.journal.length = 0;
  await revenirApres(page, 5);
  await expect.poll(demandes, { timeout: 25_000 }).toBeGreaterThan(3);
});

test('le guide d’une liste M3U arrive tout seul, dès l’accueil', async ({ page, fournisseur }) => {
  await page.goto('/');
  await page.getByText('Lien M3U').click();
  await page.getByLabel('Lien', { exact: true }).fill(`${fournisseur.url}/liste.m3u`);
  await bouton(page, 'Se connecter').click();
  await expect(titre(page, 'En direct maintenant')).toBeVisible({ timeout: 20_000 });
  await expect(page.getByText(/^Jusqu’à /).filter({ visible: true }).first()).toBeVisible({ timeout: 15_000 });
});

test('un épisode rendu par la télé à l’iPhone peut enchaîner sur le suivant', async ({ page, fournisseur }) => {
  await poserChromecast(page);
  await seConnecter(page, fournisseur);
  await onglet(page, 'Séries').click();
  await bouton(page, /^Les Marées/).filter({ visible: true }).first().click();
  await expect(titre(page, 'Séries')).toHaveCount(0);
  await bouton(page, 'Regarder sur la télé').filter({ visible: true }).last().click();
  await page.getByText('Salon').click();
  await bouton(page, /^1\. /).filter({ visible: true }).first().click();
  await expect(bouton(page, 'Pause').filter({ visible: true }).first()).toBeVisible();
  await page.getByText('Revenir sur l’iPhone').click();
  await videoEnMarche(page);
  if (!(await bouton(page, 'Épisode suivant').isVisible())) await page.mouse.click(200, 300);
  await page.getByText('Épisode suivant').click();
  await expect(page.getByText(/^S\d+ É2/).filter({ visible: true }).first()).toBeVisible();
  await videoEnMarche(page);
});
