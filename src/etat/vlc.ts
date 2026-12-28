/** Le lecteur VLC lit tous les formats. Il n’existe que dans la version complète de l’appli, pas dans Expo Go. */
import { requireOptionalNativeModule } from 'expo';
import type { Pilote } from '@/domaine/seance';

export const AVEC_VLC = !!requireOptionalNativeModule('ExpoLibVlcPlayer');

type Commandes = Pick<Pilote, 'lire' | 'pause' | 'aller' | 'audio' | 'sousTitre'> & { petiteFenetre: () => void };

let vue: Commandes | undefined;
let depart = 0;

/** La vue à l’écran reçoit les ordres ; rend de quoi la débrancher. */
export function brancherVlc(commandes: Commandes): () => void {
  vue = commandes;
  return () => {
    if (vue === commandes) vue = undefined;
  };
}

/** Où commencer, en secondes, au montage de la vue. */
export const departVlc = () => depart;
export const petiteFenetreVlc = () => vue?.petiteFenetre();

/** L’adresse, le son et la vitesse viennent de l’état de la lecture : la vue se recharge toute seule. */
export const piloteVlc: Pilote = {
  charger: (_essai, d) => void (depart = d),
  lire: () => vue?.lire(),
  pause: () => vue?.pause(),
  aller: (t) => vue?.aller(t),
  audio: (cle) => vue?.audio(cle),
  sousTitre: (cle) => vue?.sousTitre(cle),
  muet: () => undefined,
  vitesse: () => undefined,
  image: () => undefined,
  vider: () => undefined,
};
