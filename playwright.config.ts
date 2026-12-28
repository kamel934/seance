import { defineConfig } from '@playwright/test';

/** Essais de bout en bout : la vraie appli dans un navigateur, face à un faux fournisseur et une fausse télé. */
export default defineConfig({
  testDir: 'essais',
  outputDir: 'essais/resultats',
  fullyParallel: true,
  workers: 4,
  timeout: 70_000,
  expect: { timeout: 10_000 },
  reporter: [['list']],
  use: {
    baseURL: 'http://127.0.0.1:8470',
    // Edge sait lire les vidéos H.264 et le HLS ; le Chromium de Playwright, non.
    channel: 'msedge',
    viewport: { width: 440, height: 956 },
    locale: 'fr-FR',
    timezoneId: 'Europe/Paris',
    actionTimeout: 10_000,
    launchOptions: { args: ['--autoplay-policy=no-user-gesture-required'] },
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure',
  },
  webServer: { command: 'node essais/servir.ts 8470', url: 'http://127.0.0.1:8470', reuseExistingServer: true },
});
