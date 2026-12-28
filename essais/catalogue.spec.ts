import { episodesDe } from '../faux-serveur/fournisseur.ts';
import { bouton, expect, onglet, seConnecter, test, titre, videoEnMarche } from './outils.ts';

test('un film ajouté à Ma liste se retrouve sur l’accueil, même après un redémarrage', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await expect(titre(page, 'Ma liste')).toHaveCount(0);
  await onglet(page, 'Films').click();
  await bouton(page, /^Périhélie/).filter({ visible: true }).first().click();
  await bouton(page, 'Ma liste').click();
  await page.goto('/');
  await expect(titre(page, 'Ma liste')).toBeVisible();
});

test('une catégorie se cherche, s’ouvre, s’épingle, et la grille se trie', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await onglet(page, 'Films').click();
  await bouton(page, 'Catégories').filter({ visible: true }).click();
  await page.getByLabel('Chercher une catégorie').fill('docu');
  await bouton(page, 'Épingler Documentaires').click();
  await bouton(page, /^Documentaires, \d+$/).filter({ visible: true }).last().click();
  const puces = page.getByRole('button', { name: 'Documentaires', exact: true }).filter({ visible: true });
  await expect(puces.first()).toBeVisible();
  await bouton(page, 'Tous').filter({ visible: true }).click();
  // Épinglée, elle passe devant les autres : juste après « Catégories » et « Tous ».
  await expect(page.getByRole('button', { name: /^(Catégories|Tous|Documentaires)$/ }).filter({ visible: true })).toHaveText(['Catégories', 'Tous', 'Documentaires']);

  await bouton(page, /^Trier/).filter({ visible: true }).click();
  await page.getByRole('menuitem', { name: 'De A à Z' }).click();
  await expect(bouton(page, 'Trier : De A à Z').filter({ visible: true })).toBeVisible();
  // Les affiches dans l’ordre où on les lit, et l’ordre alphabétique d’une vidéothèque : sans compter l’article.
  const premiers = await page.getByRole('button', { name: /, \d{4}$/ }).filter({ visible: true }).evaluateAll((l) =>
    l
      .map((x) => ({ nom: x.getAttribute('aria-label') ?? '', cadre: x.getBoundingClientRect() }))
      .filter((x) => x.cadre.top >= 0 && x.cadre.top < window.innerHeight)
      .sort((a, b) => a.cadre.top - b.cadre.top || a.cadre.left - b.cadre.left)
      .map((x) => x.nom.replace(/^(Le|La|Les|Un|Une) |^L’/, '')),
  );
  expect(premiers.length).toBeGreaterThan(5);
  expect(premiers).toEqual([...premiers].sort(new Intl.Collator('fr').compare));
});

test('un film en plusieurs versions : le choix est retenu, et c’est bien cette version qui se lit', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await page.goto('/film/la-veilleuse-2026');
  // Le navigateur n’a pas VLC : la 4K, en MKV, n’est ni choisie d’office ni proposée au toucher.
  await expect(page.getByLabel(/^Version : Full HD/)).toBeVisible();
  await bouton(page, 'Version').click();
  const copies = fournisseur.fournisseur.films.filter((f) => /la veilleuse/i.test(f.nom));
  await expect(page.getByText(`Le même film apparaît ${copies.length} fois dans tes listes. Tout est réuni ici.`)).toBeVisible();
  await expect(bouton(page, /^4K/)).toBeDisabled();
  await bouton(page, /^Qualité standard Français, MP4/).click();
  await expect(page.getByLabel(/^Version : Qualité standard/)).toBeVisible();
  await page.reload();
  await expect(page.getByLabel(/^Version : Qualité standard/)).toBeVisible();
  await bouton(page, 'Lecture').filter({ visible: true }).click();
  await videoEnMarche(page);
  const voulue = copies.find((f) => f.nom.startsWith('FR - '));
  expect(fournisseur.journal.filter((l) => l.startsWith('/movie/'))[0]).toContain(`/${voulue?.id}.mp4`);
});

test('une série en VF et en VOST : on choisit, et les épisodes suivent', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await page.goto('/serie/les-marees-2026');
  await bouton(page, 'Version').click();
  await bouton(page, /^Version originale sous-titrée/).click();
  await page.reload();
  await bouton(page, /^2\. /).filter({ visible: true }).first().click();
  await videoEnMarche(page);
  const vost = fournisseur.fournisseur.series.find((s) => /les mar[ée]es.*vost/i.test(s.nom));
  const episode = vost && episodesDe(vost).find((e) => e.saison === 1 && e.numero === 2);
  expect(fournisseur.journal.filter((l) => l.startsWith('/series/'))[0]).toContain(`/${episode?.id}.`);
});

test('le contenu pour adultes est masqué tant qu’on ne l’a pas demandé', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  const chercher = async () => {
    await page.goto('/recherche');
    await page.getByPlaceholder('Film, série, chaîne ou programme').fill('film pour adultes');
  };
  await chercher();
  await expect(page.getByText(/^Rien pour/)).toBeVisible();
  await page.goto('/sources');
  await page.getByRole('switch', { name: 'Contenu pour adultes' }).click();
  await chercher();
  await expect(bouton(page, /Film pour adultes/i).filter({ visible: true }).first()).toBeVisible();
});

test('seules les listes françaises sont affichées, et les autres reviennent d’un geste', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  const compter = async () => {
    await page.goto('/films');
    const texte = await page.getByText(/^[\d\s  ]+ films$/).filter({ visible: true }).first().innerText();
    return Number(texte.replace(/\D/g, ''));
  };
  const francais = await compter();
  await page.goto('/sources');
  await bouton(page, /^Langues/).click();
  await bouton(page, 'Toutes').click();
  expect(await compter()).toBeGreaterThan(francais);
});

test('une deuxième source s’ajoute, se renomme, puis se retire sans toucher à la première', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await page.goto('/sources');
  await page.getByText('Lien M3U').last().click();
  await page.getByLabel('Lien', { exact: true }).fill(`${fournisseur.url}/liste.m3u`);
  await bouton(page, 'Se connecter').click();
  await expect(bouton(page, /^Vacances, /).first()).toBeVisible({ timeout: 20_000 });

  page.once('dialog', (d) => void d.accept('Chez mamie'));
  await bouton(page, /^Vacances, /).first().click();
  await bouton(page, 'Renommer').click();
  await expect(bouton(page, /^Chez mamie, /).first()).toBeVisible();

  page.once('dialog', (d) => void d.accept());
  await bouton(page, /^Chez mamie, /).first().click();
  await bouton(page, 'Retirer').click();
  await expect(bouton(page, /^Chez mamie, /)).toHaveCount(0);
  await page.goto('/');
  await expect(titre(page, 'Nouveaux films')).toBeVisible();
});

test('un programme à venir se coche pour être prévenu', async ({ page, fournisseur }) => {
  await seConnecter(page, fournisseur);
  await onglet(page, 'Direct').click();
  await expect(bouton(page, /Regarder UNE en plein écran/)).toBeVisible();
  // Dans le guide, le premier programme d’une ligne est en cours ; le suivant est à venir.
  await page.getByRole('button', { name: /, UNE$/ }).nth(1).click();
  const rappel = bouton(page, /^Me prévenir au début de /);
  await expect(rappel).toHaveText('Rappel');
  await rappel.click();
  await expect(rappel).toHaveText('Prévu');
});
