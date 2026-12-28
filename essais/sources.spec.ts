import { bouton, expect, onglet, saisir, seConnecter, test, titre } from './outils.ts';

test('coller le message du fournisseur suffit pour se connecter, et l’appli s’en souvient', async ({ page, context, fournisseur }) => {
  await context.grantPermissions(['clipboard-read', 'clipboard-write']);
  await page.goto('/');
  await page.evaluate((t) => navigator.clipboard.writeText(t), `Xtream Codes:\n👤 Username: demo\n🔑 Password: secret\n🌐 Server URL (Most Apps): ${fournisseur.url}`);
  await bouton(page, /^Coller le message reçu/).click();
  await expect(page.getByLabel('Serveur')).toHaveValue(fournisseur.url);
  await expect(page.getByLabel('Identifiant')).toHaveValue('demo');
  await bouton(page, 'Se connecter').click();
  await expect(titre(page, 'Nouveaux films')).toBeVisible({ timeout: 20_000 });

  await page.reload();
  await expect(titre(page, 'Nouveaux films')).toBeVisible();
  await expect(page.getByLabel('Serveur')).toHaveCount(0);
});

for (const [cas, utilisateur, motDePasse, message] of [
  ['un mauvais mot de passe', 'demo', 'faux', /mot de passe/i],
  ['un abonnement terminé', 'expire', 'secret', /abonnement est terminé/i],
  ['un serveur qui bloque', 'bloque', 'secret', /refuse l’accès/i],
] as const)
  test(`${cas} est expliqué`, async ({ page, fournisseur }) => {
    await saisir(page, fournisseur.url, utilisateur, motDePasse);
    await expect(page.getByText(message).filter({ visible: true }).last()).toBeVisible();
    await expect(titre(page, 'Séance')).toBeVisible();
  });

test('un lien M3U donne aussi les chaînes, les films et les séries', async ({ page, fournisseur }) => {
  await page.goto('/');
  await page.getByText('Lien M3U').click();
  await page.getByLabel('Lien', { exact: true }).fill(`${fournisseur.url}/get.php?username=demo&password=secret&type=m3u_plus&output=mpegts`);
  await bouton(page, 'Se connecter').click();
  await expect(titre(page, 'Nouveaux films')).toBeVisible({ timeout: 20_000 });
  await expect(titre(page, 'En direct maintenant')).toBeVisible();
  await expect(titre(page, 'Nouvelles séries')).toBeVisible();
  await onglet(page, 'Séries').click();
  await bouton(page, /^Les Marées/).filter({ visible: true }).first().click();
  await expect(page.getByText(/^1\. /).filter({ visible: true }).first()).toBeVisible();
});

test('serveur en panne au démarrage : le dernier catalogue reste là', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  fournisseur.pannes.add('/player_api.php');
  await page.reload();
  await expect(titre(page, 'Nouveaux films')).toBeVisible();
});
