import { bouton, expect, onglet, seConnecter, test, titre, videoEnMarche } from './outils.ts';

test('l’aperçu démarre, une chaîne se change dans la grille puis en plein écran', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await onglet(page, 'Direct').click();
  await videoEnMarche(page);
  await page.getByText('Terminus Nord').filter({ visible: true }).first().click();
  await expect(bouton(page, /Regarder HEXA en plein écran/)).toBeVisible();
  await videoEnMarche(page);
  await bouton(page, 'Plein écran').click();
  await expect(titre(page, 'Terminus Nord')).toBeVisible();
  await bouton(page, /^DEUX, /).click();
  await expect(titre(page, 'Quart de nuit')).toBeVisible();
  await videoEnMarche(page);
  await bouton(page, 'Voir le guide TV').click();
  await expect(bouton(page, /Regarder DEUX en plein écran/)).toBeVisible();
});

test('une chaîne favorite se retrouve dans Favoris', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await onglet(page, 'Direct').click();
  await page.getByText('Terminus Nord').filter({ visible: true }).first().click();
  await bouton(page, 'Chaîne favorite').click();
  await bouton(page, 'Favoris').click();
  await expect(page.getByText('Terminus Nord').filter({ visible: true }).first()).toBeVisible();
  await expect(page.getByText('Minuit moins une').filter({ visible: true })).toHaveCount(0);
});

test('une chaîne coupée est expliquée', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  fournisseur.pannes.add('/live/');
  await onglet(page, 'Direct').click();
  await expect(bouton(page, 'Réessayer')).toBeVisible({ timeout: 30_000 });
  fournisseur.pannes.clear();
  await bouton(page, 'Réessayer').click();
  await videoEnMarche(page);
});
