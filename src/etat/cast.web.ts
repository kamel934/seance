/**
 * Un navigateur n’a pas de Chromecast. Les essais automatiques posent ici un faux appareil,
 * qui se comporte comme un vrai aux yeux du reste de l’appli.
 */
import type { Google } from './cast.types';

export const google: Google | undefined = (globalThis as { chromecastDEssai?: Google }).chromecastDEssai;
