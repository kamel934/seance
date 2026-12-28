/** Ce que partagent les essais : un faux fournisseur par processus, et les gestes courants de l’utilisateur. */
import { test as base, expect, type Page } from '@playwright/test';
import { demarrer } from '../faux-serveur/serveur.ts';

type Fournisseur = Awaited<ReturnType<typeof demarrer>>;

export const test = base.extend<{ remettreAZero: void }, { fournisseur: Fournisseur }>({
  fournisseur: [
    // Playwright exige cette écriture, même sans rien à y prendre.
    // eslint-disable-next-line no-empty-pattern
    async ({}, donner) => {
      const f = await demarrer({ volume: 60 });
      await donner(f);
      await f.arreter();
    },
    { scope: 'worker' },
  ],
  remettreAZero: [
    async ({ fournisseur }, donner) => {
      fournisseur.pannes.clear();
      fournisseur.compte.fin = Date.UTC(2027, 2, 14, 12) / 1000;
      fournisseur.journal.length = 0;
      await donner();
    },
    { auto: true },
  ],
});
export { expect };

export const bouton = (page: Page, nom: string | RegExp) => page.getByRole('button', typeof nom === 'string' ? { name: nom, exact: true } : { name: nom });
/** Un titre écrit en grand sur l’écran affiché. */
export const titre = (page: Page, nom: string | RegExp) => page.getByRole('heading', { name: nom }).filter({ visible: true });
export const onglet = (page: Page, nom: string) => page.getByRole('link', { name: nom, exact: true });

/** Tape les codes dans le formulaire de bienvenue. */
export async function saisir(page: Page, serveur: string, utilisateur = 'demo', motDePasse = 'secret') {
  await page.goto('/');
  await page.getByLabel('Serveur').fill(serveur);
  await page.getByLabel('Identifiant').fill(utilisateur);
  await page.getByLabel('Mot de passe', { exact: true }).fill(motDePasse);
  await bouton(page, 'Se connecter').click();
}

/** Appli déjà configurée, sur l’accueil. */
export async function seConnecter(page: Page, f: Fournisseur) {
  await saisir(page, f.url);
  await expect(titre(page, 'Nouveaux films')).toBeVisible({ timeout: 20_000 });
}

/** Où en est la vidéo affichée, en secondes. */
export const position = (page: Page) => page.evaluate(() => Math.max(0, ...[...document.querySelectorAll('video')].map((v) => v.currentTime)));
/** Attend que l’image avance vraiment. L’appli relance d’elle-même une chaîne figée depuis 15 s : on lui en laisse le temps. */
export async function videoEnMarche(page: Page, apres = 0.5) {
  await expect.poll(() => position(page), { timeout: 25_000 }).toBeGreaterThan(apres);
}

/** L’utilisateur revient dans l’appli, restée ouverte, après autant d’heures. */
export const revenirApres = (page: Page, heures: number) =>
  page.evaluate((ms) => {
    const vrai = Date.now;
    Date.now = () => vrai() + ms;
    document.dispatchEvent(new Event('visibilitychange'));
  }, heures * 3600_000);
