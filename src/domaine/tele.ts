/**
 * Une vidéo lue par un Chromecast : ce qu’on lui envoie, ce qu’il répond, la reprise et l’épisode suivant.
 * Ne connaît pas le module de Google : il parle à un `Lien`, branché ailleurs.
 */
import { direPanneTele, type EssaiTele, type Panne } from './lecture';
import type { Version } from './catalogue';
import { memeOeuvre, type Media, type Piste } from './seance';

export interface Appareil {
  id: string;
  nom: string;
}

export interface VideoTele extends EssaiTele {
  /** Voyage avec la vidéo, pour la reconnaître en rouvrant l’appli. */
  cle: string;
  direct: boolean;
  /** Secondes. */
  depart: number;
  /** 1 : vitesse normale. */
  vitesse: number;
  titre: string;
  sousTitre?: string;
  image?: string;
}

/** Les ordres que comprend un Chromecast. */
export interface Lien {
  connecter: (id: string) => Promise<void>;
  /** Arrête aussi la vidéo sur la télé. */
  quitter: () => Promise<void>;
  charger: (v: VideoTele) => Promise<void>;
  lire: () => Promise<void>;
  pause: () => Promise<void>;
  aller: (secondes: number) => Promise<void>;
  /** De 0 à 1. */
  volume: (v: number) => Promise<void>;
  pistes: (cles: string[]) => Promise<void>;
  vitesse: (v: number) => Promise<void>;
}

export type SignalTele =
  | { type: 'connecte'; appareil: Appareil; volume: number }
  | { type: 'deconnecte' | 'fin' | 'erreur' }
  | { type: 'media'; cle: string }
  | { type: 'etat'; etat: 'charge' | 'joue' | 'pause' }
  | { type: 'temps'; position: number; duree: number }
  | { type: 'volume'; volume: number }
  | { type: 'pistes'; audio: Piste[]; sousTitres: Piste[] };

export interface EtatTele {
  connexion: 'aucune' | 'en cours' | 'faite';
  appareil?: Appareil;
  /** Pourquoi la dernière connexion a raté. */
  echec?: string;
  media?: Media;
  phase: 'repos' | 'chargement' | 'lecture' | 'fin' | 'panne';
  panne?: Panne;
  joue: boolean;
  position: number;
  duree: number;
  volume: number;
  vitesse: number;
  audio: Piste[];
  sousTitres: Piste[];
}

const SANS_VIDEO = { media: undefined, panne: undefined, phase: 'repos', joue: false, position: 0, duree: 0, vitesse: 1, audio: [], sousTitres: [] } as const satisfies Partial<EtatTele>;
export const SANS_TELE: EtatTele = { ...SANS_VIDEO, audio: [], sousTitres: [], connexion: 'aucune', appareil: undefined, echec: undefined, volume: 0 };

export interface DehorsTele {
  lien: Lien;
  essais: (m: Media) => EssaiTele[];
  publier: (e: EtatTele) => void;
  noter: (m: Media, position: number, duree: number) => void;
  /** L’épisode d’après, prêt à être lancé. */
  suivant: (m: Media) => Media | undefined;
  /** La vidéo que la télé passe déjà, d’après sa clé. */
  retrouver: (cle: string) => Promise<Media | undefined>;
}

const PATIENCE = 25_000;
const PAS_DE_NOTE = 5_000;

export function creerTele({ lien, essais, publier, noter: enregistrer, suivant, retrouver }: DehorsTele) {
  let etat = SANS_TELE;
  let attendu: Media | undefined;
  let patience: ReturnType<typeof setTimeout> | undefined;
  let liste: EssaiTele[] = [];
  let rang = 0;
  let note = 0;
  let vivant = 0;
  let envoi = 0;
  let cible: { position: number; jusque: number } | undefined;

  const mettre = (e: Partial<EtatTele>) => publier((etat = { ...etat, ...e }));
  /** Un ordre perdu en route n’arrête rien : la télé redira son état. */
  const ordonner = (p: Promise<void>) => void p.catch(() => undefined);

  function noter() {
    note = Date.now();
    if (etat.media && etat.media.genre !== 'direct' && etat.duree > 0) enregistrer(etat.media, etat.position, etat.duree);
  }

  function rater() {
    clearTimeout(patience);
    attendu = undefined;
    const nom = etat.appareil?.nom ?? 'La télé';
    mettre({ ...SANS_TELE, echec: `${nom} ne répond pas` });
  }

  function charger() {
    const { media } = etat;
    const essai = liste[rang];
    if (!media) return;
    if (!essai) return mettre({ phase: 'panne', joue: false, panne: direPanneTele(media.genre, liste.length > 0) });
    const direct = media.genre === 'direct';
    const sien = rang;
    const refuser = () => {
      if (etat.media === media && rang === sien) echouer();
    };
    envoi = Date.now();
    // La télé peut encore donner la position de la vidéo d’avant.
    cible = { position: etat.position, jusque: envoi + 8_000 };
    mettre({ phase: 'chargement', panne: undefined, joue: true, audio: [], sousTitres: [] });
    lien.charger({ ...essai, cle: media.cle, direct, depart: direct ? 0 : etat.position, vitesse: etat.vitesse, titre: media.titre, sousTitre: media.sousTitre, image: media.image }).catch(refuser);
  }

  function echouer() {
    rang++;
    charger();
  }

  const activer = () => ordonner(lien.pistes([...etat.audio, ...etat.sousTitres].filter((p) => p.active).map((p) => p.cle)));

  const tele = {
    /** Clé de la vidéo que passe la télé. */
    enCours: () => etat.media?.cle,

    /** Relie l’iPhone à cette télé, puis y lance la vidéo. */
    connecter(appareil: Appareil, media?: Media) {
      if (etat.connexion === 'faite' && etat.appareil?.id === appareil.id) return void (media && tele.envoyer(media));
      noter();
      attendu = media;
      mettre({ ...SANS_TELE, connexion: 'en cours', appareil });
      clearTimeout(patience);
      patience = setTimeout(rater, PATIENCE);
      lien.connecter(appareil.id).catch(rater);
    },

    envoyer(media: Media) {
      noter();
      const vitesse = memeOeuvre(etat.media, media) ? etat.vitesse : 1;
      liste = essais(media);
      rang = 0;
      note = Date.now();
      mettre({ ...SANS_VIDEO, audio: [], sousTitres: [], vitesse, media, position: media.depart ?? 0 });
      charger();
    },

    reessayer() {
      rang = 0;
      charger();
    },

    suivant() {
      const media = etat.media && suivant(etat.media);
      if (media) tele.envoyer(media);
    },

    /** Rend la main à l’iPhone, avec de quoi continuer au même endroit. */
    quitter(): Media | undefined {
      const { media, position, phase } = etat;
      noter();
      clearTimeout(patience);
      attendu = undefined;
      ordonner(lien.quitter());
      mettre(SANS_TELE);
      return media && { ...media, depart: phase === 'fin' || media.genre === 'direct' ? 0 : position };
    },

    basculer() {
      if (etat.phase === 'panne' || etat.phase === 'fin') {
        if (etat.phase === 'fin') mettre({ position: 0 });
        return tele.reessayer();
      }
      mettre({ joue: !etat.joue });
      if (etat.joue) return ordonner(lien.lire());
      noter();
      ordonner(lien.pause());
    },

    aller(secondes: number) {
      if (!etat.media || etat.media.genre === 'direct') return;
      const position = Math.max(0, Math.min(etat.duree || Infinity, secondes));
      // La télé n’a plus rien en mémoire : il faut lui renvoyer la vidéo.
      if (etat.phase === 'fin') {
        if (position >= etat.duree) return;
        mettre({ position });
        return tele.reessayer();
      }
      cible = { position, jusque: Date.now() + 4_000 };
      mettre({ position });
      ordonner(lien.aller(position));
    },

    sauter: (secondes: number) => tele.aller(etat.position + secondes),

    regler(volume: number) {
      mettre({ volume });
      ordonner(lien.volume(volume));
    },

    choisirAudio(cle: string) {
      mettre({ audio: etat.audio.map((p) => ({ ...p, active: p.cle === cle })) });
      activer();
    },

    choisirSousTitre(cle: string | undefined) {
      mettre({ sousTitres: etat.sousTitres.map((p) => ({ ...p, active: p.cle === cle })) });
      activer();
    },

    choisirVitesse(vitesse: number) {
      const { media, vitesse: avant } = etat;
      if (!media || media.genre === 'direct') return;
      mettre({ vitesse });
      // Certaines télés ne savent pas changer de vitesse : on montre ce qui se passe vraiment.
      lien.vitesse(vitesse).catch(() => etat.media === media && etat.vitesse === vitesse && mettre({ vitesse: avant }));
    },

    /** La même vidéo dans une autre version, au même endroit. */
    changerVersion(choisie: Version) {
      if (etat.media) tele.envoyer({ ...etat.media, choisie, depart: etat.position });
    },

    /** Ce que dit la télé. */
    signaler(s: SignalTele): void {
      switch (s.type) {
        case 'connecte': {
          clearTimeout(patience);
          const media = attendu;
          attendu = undefined;
          mettre({ connexion: 'faite', appareil: s.appareil, echec: undefined, volume: s.volume });
          if (media) tele.envoyer(media);
          return;
        }
        case 'deconnecte':
          if (etat.connexion === 'aucune') return;
          if (etat.connexion === 'en cours') return rater();
          noter();
          return mettre(SANS_TELE);
        case 'volume':
          return mettre({ volume: s.volume });
        case 'media':
          if (etat.media || attendu) return;
          return void retrouver(s.cle).then((media) => {
            if (!media || etat.media || etat.connexion !== 'faite') return;
            liste = essais(media);
            rang = 0;
            mettre({ media });
          });
      }
      if (!etat.media) return;
      switch (s.type) {
        case 'etat':
          vivant = Date.now();
          if (etat.phase === 'panne') return;
          return mettre(s.etat === 'charge' ? { phase: 'chargement' } : { phase: 'lecture', joue: s.etat === 'joue' });
        case 'temps': {
          const t = (vivant = Date.now());
          if (cible && t < cible.jusque && Math.abs(s.position - cible.position) > 3) return;
          cible = undefined;
          mettre({ position: s.position, duree: etat.media.genre === 'direct' ? 0 : s.duree || etat.duree });
          if (t - note >= PAS_DE_NOTE) noter();
          return;
        }
        case 'pistes':
          return mettre({ audio: s.audio, sousTitres: s.sousTitres });
        case 'fin': {
          // Un direct qui s’arrête a été coupé par le serveur.
          if (etat.media.genre === 'direct') return tele.signaler({ type: 'erreur' });
          mettre({ phase: 'fin', joue: false, position: etat.duree });
          noter();
          // En rouvrant l’appli longtemps après la fin, personne n’attend plus la suite.
          if (Date.now() - vivant < 15_000) tele.suivant();
          return;
        }
        case 'erreur':
          // La télé répète parfois l’échec de la version précédente.
          if (Date.now() - envoi > 1_500) echouer();
          return;
      }
    },
  };
  return tele;
}
