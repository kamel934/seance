import { bouton, expect, onglet, position, seConnecter, test, titre, videoEnMarche } from './outils.ts';

test('un film arrêté en route reprend au même endroit', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await onglet(page, 'Films').click();
  await bouton(page, /^La Veilleuse/).filter({ visible: true }).first().click();
  await bouton(page, 'Lecture').filter({ visible: true }).click();
  await videoEnMarche(page);
  for (let i = 0; i < 9; i++) await bouton(page, 'Avancer de 10 secondes').click();
  await videoEnMarche(page, 92);
  await bouton(page, 'Fermer le lecteur').click();

  await expect(bouton(page, /^Reprendre/).filter({ visible: true }).first()).toBeVisible();
  await bouton(page, /^Reprendre/).filter({ visible: true }).first().click();
  await videoEnMarche(page, 88);
  expect(await position(page)).toBeLessThan(110);
});

test('à la fin d’un épisode, le suivant est proposé puis lancé', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await onglet(page, 'Séries').click();
  await bouton(page, /^Les Marées/).filter({ visible: true }).first().click();
  await bouton(page, /^1\. /).filter({ visible: true }).first().click();
  await videoEnMarche(page);
  await expect(page.getByText(/^S\d+ É1/).filter({ visible: true })).toBeVisible();
  const curseur = page.getByRole('slider', { name: 'Position' });
  const cadre = await curseur.boundingBox();
  if (!cadre) throw new Error('curseur introuvable');
  await page.mouse.click(cadre.x + cadre.width - 3, cadre.y + cadre.height / 2);
  await bouton(page, 'Lire l’épisode suivant').click({ timeout: 20_000 });
  await expect(page.getByText(/^S\d+ É2/).filter({ visible: true })).toBeVisible();
  await expect.poll(() => position(page), { timeout: 15_000 }).toBeLessThan(20);
  // Les commandes de l’épisode précédent finissent de s’effacer.
  await expect(bouton(page, 'Fermer le lecteur')).toHaveCount(1);
  await bouton(page, 'Fermer le lecteur').click();
  await expect(bouton(page, /^(Lecture|Reprendre) S\d+ É2/)).toBeVisible();
});

test('une vidéo refusée par le serveur est expliquée, et réessayer suffit quand il revient', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  fournisseur.pannes.add('/movie/');
  await page.goto('/film/la-veilleuse-2026');
  await bouton(page, 'Lecture').filter({ visible: true }).click();
  await expect(page.getByText('Le serveur a un problème')).toBeVisible({ timeout: 25_000 });
  fournisseur.pannes.clear();
  await bouton(page, 'Réessayer').click();
  await videoEnMarche(page);
});

test('chercher sans accent trouve quand même', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await onglet(page, 'Rechercher').click();
  await page.getByPlaceholder('Film, série, chaîne ou programme').fill('meridien');
  await bouton(page, /^Le Dernier Méridien/).filter({ visible: true }).first().click();
  await expect(titre(page, 'Le Dernier Méridien').first()).toBeVisible();
});
