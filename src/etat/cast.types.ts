import type { Appareil, Lien, SignalTele } from '@/domaine/tele';

/** Ce que l’appli attend du module Chromecast de Google. */
export interface Google extends Lien {
  /** Cherche les Chromecast du Wi-Fi ; rend de quoi arrêter. */
  chercher: (voir: (appareils: Appareil[]) => void) => () => void;
  /** Raconte tout ce qui se passe sur la télé. */
  ecouter: (signaler: (s: SignalTele) => void) => void;
}
