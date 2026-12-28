/** Regarder sur la télé : par Chromecast, ou par AirPlay sur une Apple TV. */
import { useEffect, useState } from 'react';
import { create } from 'zustand';
import { useShallow } from 'zustand/shallow';
import { essaisTele } from '@/domaine/lecture';
import type { EtatLecture, Media } from '@/domaine/seance';
import { creerTele, SANS_TELE, type Appareil, type EtatTele, type Lien } from '@/domaine/tele';
import { google } from './cast';
import { lecteur, useLecteur } from './lecteur';
import { mediaDepuisCle, mediaSuivant } from './medias';
import { usePreferences } from './preferences';
import { useSources } from './sources';

// ─── Chromecast ──────────────────────────────────────────────────────────────

export const useChromecast = create<EtatTele>()(() => SANS_TELE);

/** Faux dans Expo Go, où le module de Google n’existe pas. */
export const AVEC_CHROMECAST = !!google;
const absent = () => Promise.reject(new Error('pas de module Chromecast'));
const ABSENT: Lien = { connecter: absent, quitter: absent, charger: absent, lire: absent, pause: absent, aller: absent, volume: absent, pistes: absent, vitesse: absent };
const lien = google ?? ABSENT;

export const chromecast = creerTele({
  lien: {
    ...lien,
    charger(v) {
      // Beaucoup d’abonnements n’acceptent qu’un écran à la fois.
      lecteur.fermer();
      return lien.charger(v);
    },
  },
  essais: (m) => essaisTele(m, useSources.getState().sources),
  publier: (e) => useChromecast.setState(e, true),
  noter: ({ repere, suivant }, position, duree) => repere && usePreferences.getState().noter(repere, position, duree, suivant),
  suivant: mediaSuivant,
  retrouver: mediaDepuisCle,
});
google?.ecouter(chromecast.signaler);

const RECHERCHE = 10_000;

/** Chromecast du Wi-Fi, cherchés tant que l’écran est ouvert ; `cherche` devient faux quand il n’y a plus grand-chose à attendre. */
export function useAppareils(): { appareils: Appareil[]; cherche: boolean } {
  const [appareils, setAppareils] = useState<Appareil[]>([]);
  const [cherche, setCherche] = useState(AVEC_CHROMECAST);
  useEffect(() => {
    if (!google) return;
    const arreter = google.chercher(setAppareils);
    const minuterie = setTimeout(() => setCherche(false), RECHERCHE);
    return () => {
      arreter();
      clearTimeout(minuterie);
    };
  }, []);
  return { appareils, cherche };
}

/** La même vidéo, à l’endroit où elle en est sur la télé ou sur l’iPhone. */
export function ouOnEnEst(media: Media): Media {
  const la = [useChromecast.getState(), useLecteur.getState()].find((e) => e.media?.cle === media.cle);
  return la && media.genre !== 'direct' ? { ...media, depart: la.position } : media;
}

// ─── AirPlay ─────────────────────────────────────────────────────────────────

/** C’est le lecteur de l’iPhone qui joue, l’image part sur la télé. */
const airplay = {
  ...lecteur,
  envoyer: (m: Media) => lecteur.ouvrir({ ...m, airplay: true }),
  suivant() {
    const m = useLecteur.getState().media;
    const apres = m && mediaSuivant(m);
    if (apres) airplay.envoyer(apres);
  },
};
useLecteur.subscribe((e, avant) => {
  if (e.surTele && e.phase === 'fin' && avant.phase !== 'fin') airplay.suivant();
});

// ─── L’un ou l’autre ─────────────────────────────────────────────────────────

export type Moyen = 'Chromecast' | 'AirPlay';
const lequel = (relie: boolean, surTele: boolean): Moyen | undefined => (relie ? 'Chromecast' : surTele ? 'AirPlay' : undefined);

/** Comment l’image arrive sur la télé ; rien si elle reste sur l’iPhone. */
export const moyen = () => lequel(useChromecast.getState().connexion === 'faite', useLecteur.getState().surTele);
export function useMoyen(): Moyen | undefined {
  const relie = useChromecast((e) => e.connexion === 'faite');
  const surTele = useLecteur((e) => e.surTele);
  return lequel(relie, surTele);
}

type Vu = Pick<EtatLecture, keyof EtatLecture & keyof EtatTele>;

/** Ce qui passe sur la télé, ou sur l’iPhone sans télé. */
export const enCours = (): Vu => (moyen() === 'Chromecast' ? useChromecast : useLecteur).getState();
export function useEnCours<T>(lire: (e: Vu) => T): T {
  // Un comparateur chacun : partagé, il verrait un changement à chaque lecture.
  const la = useChromecast(useShallow(lire));
  const ici = useLecteur(useShallow(lire));
  return useMoyen() === 'Chromecast' ? la : ici;
}

/** Une vidéo passe en ce moment sur la télé. */
export function useTelevise(): boolean {
  const media = useEnCours((e) => !!e.media);
  return !!useMoyen() && media;
}

/** Les commandes de la télé. */
export const telecommande = () => (moyen() === 'Chromecast' ? chromecast : airplay);

/** « Salon », ou « ta télé » quand AirPlay ne dit pas laquelle. */
export function useNomTele(): string {
  const nom = useChromecast((e) => e.appareil?.nom);
  return useMoyen() === 'Chromecast' && nom ? nom : 'ta télé';
}
