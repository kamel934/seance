import { journalTele, poserChromecast, telecommandeDEssai } from './chromecast.ts';
import { bouton, expect, onglet, seConnecter, test, titre, videoEnMarche } from './outils.ts';

test('un film part sur la télé, puis revient sur l’iPhone au même endroit', async ({ page, fournisseur }) => {
  await poserChromecast(page, { duree: 200 });
  await seConnecter(page, fournisseur);
  await page.goto('/film/la-veilleuse-2026');
  await bouton(page, 'Sur la télé').click();
  await bouton(page, /^Salon/).or(page.getByText('Salon')).first().click();
  await expect(titre(page, 'La Veilleuse')).toBeVisible();
  for (let i = 0; i < 6; i++) await bouton(page, 'Avancer de 10 secondes').click();
  await expect(page.getByText(/^1:0\d$/)).toBeVisible();
  await page.getByText('Revenir sur l’iPhone').click();
  await videoEnMarche(page, 59);
  expect(await journalTele(page)).toContain('quitter');
});

test('un format refusé par la télé : l’autre version est essayée', async ({ page, fournisseur }) => {
  await poserChromecast(page, { refuse: ['.mp4'] });
  await seConnecter(page, fournisseur);
  await page.goto('/film/la-veilleuse-2026');
  await bouton(page, 'Sur la télé').click();
  await page.getByText('Salon').click();
  await expect.poll(async () => (await journalTele(page)).filter((l) => l.startsWith('charger')).at(-1) ?? '').toContain('.mkv');
  await expect(bouton(page, 'Pause').filter({ visible: true }).first()).toBeVisible();
});

test('changer de version pendant que le film passe sur la télé : elle change aussi, au même endroit', async ({ page, fournisseur }) => {
  await poserChromecast(page, { duree: 200 });
  await seConnecter(page, fournisseur);
  await page.goto('/film/la-veilleuse-2026');
  await bouton(page, 'Sur la télé').click();
  await page.getByText('Salon').click();
  for (let i = 0; i < 6; i++) await bouton(page, 'Avancer de 10 secondes').click();
  await expect(page.getByText(/^1:0\d$/)).toBeVisible();
  await bouton(page, 'Réduire la télécommande').click();
  await bouton(page, 'Version').click();
  await bouton(page, /^Qualité standard Français, MP4/).click();
  await bouton(page, /^(Lecture|Reprendre)/).filter({ visible: true }).first().click();
  const voulue = fournisseur.fournisseur.films.find((f) => f.nom.startsWith('FR - La Veilleuse'));
  await expect.poll(async () => (await journalTele(page)).filter((l) => l.startsWith('charger')).at(-1) ?? '').toContain(`/${voulue?.id}.mp4`);
  await expect(page.getByText(/^1:[01]\d$/)).toBeVisible();
});

test('zapper sur la télé depuis la grille, avec le mini-lecteur et la télécommande', async ({ page, fournisseur }) => {
  await poserChromecast(page);
  await seConnecter(page, fournisseur);
  await onglet(page, 'Direct').click();
  await videoEnMarche(page);
  await bouton(page, 'Regarder sur la télé').filter({ visible: true }).first().click();
  await page.getByText('Salon').click();
  await expect(bouton(page, 'Chaîne suivante')).toBeVisible();
  await bouton(page, 'Chaîne suivante').click();
  await expect(titre(page, 'DEUX')).toBeVisible();
  await bouton(page, 'Réduire la télécommande').click();
  await expect(page.getByText('Touche ici pour la télécommande')).toBeVisible();
  await page.getByText('Terminus Nord').filter({ visible: true }).first().click();
  await expect(bouton(page, 'Télécommande : HEXA, sur Salon')).toBeVisible();
  // L’iPhone ne lit plus rien : beaucoup d’abonnements n’acceptent qu’un écran.
  expect(await page.evaluate(() => [...document.querySelectorAll('video')].filter((v) => !v.paused).length)).toBe(0);
});

test('sur la télé, les épisodes s’enchaînent tout seuls', async ({ page, fournisseur }) => {
  await poserChromecast(page);
  await seConnecter(page, fournisseur);
  await onglet(page, 'Séries').click();
  await bouton(page, /^Les Marées/).filter({ visible: true }).first().click();
  // La fiche a fini de glisser par-dessus la grille.
  await expect(titre(page, 'Séries')).toHaveCount(0);
  await bouton(page, 'Regarder sur la télé').filter({ visible: true }).last().click();
  await page.getByText('Salon').click();
  await bouton(page, /^1\. /).filter({ visible: true }).first().click();
  await expect(page.getByText(/^S\d+ É1/).filter({ visible: true }).first()).toBeVisible();
  await expect(bouton(page, 'Pause').filter({ visible: true }).first()).toBeVisible();
  await telecommandeDEssai(page, 'finir');
  await expect(page.getByText(/^S\d+ É2/).filter({ visible: true }).first()).toBeVisible();
});

test('télé éteinte pendant le film : l’appli le dit et la position est gardée', async ({ page, fournisseur }) => {
  await poserChromecast(page, { duree: 200 });
  await seConnecter(page, fournisseur);
  await page.goto('/film/la-veilleuse-2026');
  await bouton(page, 'Sur la télé').click();
  await page.getByText('Salon').click();
  for (let i = 0; i < 9; i++) await bouton(page, 'Avancer de 10 secondes').click();
  await expect(page.getByText(/^1:3\d$/)).toBeVisible();
  // Le temps restant s’affiche une fois que la télé a annoncé la durée.
  await expect(page.getByText(/^−1:[45]\d$/)).toBeVisible();
  await telecommandeDEssai(page, 'eteindre');
  await expect(page.getByText('Regarder sur', { exact: true })).toBeVisible();
  await page.getByText('Cet iPhone').click();
  await expect(bouton(page, /^Reprendre/).filter({ visible: true }).first()).toBeVisible();
});
