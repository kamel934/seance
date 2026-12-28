/**
 * Une lecture, de l’ouverture à la fin : essais successifs, relances, reprise, langues.
 * Ne connaît aucun lecteur vidéo : elle donne des ordres à un pilote, qui lui renvoie des signaux.
 */
import { signature, type Version } from './catalogue';
import { apresErreur, dansLaLangue, direPanne, type Essai, type GenreVideo, type Moteur, type Panne } from './lecture';
import type { Repere } from './reprise';

export interface Media {
  /** « direct:ID », « film:ID », « serie:ID:S:E » */
  cle: string;
  genre: GenreVideo | 'rejeu';
  titre: string;
  sousTitre?: string;
  image?: string;
  versions: Version[];
  /** Version choisie à la main. */
  choisie?: Version;
  /** Adresse déjà connue, pour un programme à revoir. */
  adresse?: string;
  /** À envoyer sur une télé par AirPlay : seul le lecteur d’Apple sait le faire. */
  airplay?: boolean;
  /** Où reprendre, en secondes. */
  depart?: number;
  /** Ce qu’il faut noter pour reprendre plus tard, et l’épisode d’après. */
  repere?: Repere;
  suivant?: Repere;
}

const choix = (m: Media) => m.choisie && signature(m.choisie);
/** La même vidéo, dans la même version : rien à relancer. */
export const memeLecture = (a: Media | undefined, b: Media): boolean => a?.cle === b.cle && choix(a) === choix(b);

/** Le même film, ou deux épisodes de la même série. */
export const memeOeuvre = (a: Media | undefined, b: Media): boolean => a?.genre === b.genre && b.genre !== 'direct' && (a.cle === b.cle || (!!b.repere && a.repere?.id === b.repere.id));

export interface Piste {
  cle: string;
  nom: string;
  langue: string;
  active: boolean;
}

export interface EtatLecture {
  media?: Media;
  essai?: Essai;
  /** Augmente à chaque chargement. */
  tour: number;
  phase: 'repos' | 'chargement' | 'lecture' | 'fin' | 'panne';
  panne?: Panne;
  /** Ce que veut l’utilisateur ; l’image peut encore se charger. */
  joue: boolean;
  /** Secondes. */
  position: number;
  duree: number;
  /** Position jusqu’où la vidéo est déjà téléchargée. */
  charge: number;
  muet: boolean;
  audio: Piste[];
  sousTitres: Piste[];
  /** L’image est sur une télé, par AirPlay. */
  surTele: boolean;
  /** 1 : vitesse normale. */
  vitesse: number;
  /** Définitions proposées par la vidéo elle-même, de la plus grande à la plus petite ; vide s’il n’y en a qu’une. */
  images: Taille[];
  /** Définition à ne pas dépasser ; absente : le lecteur choisit selon le réseau. */
  imageMax?: Taille;
  /** Définition à l’écran en ce moment. */
  image?: Taille;
}

export const AU_REPOS: EtatLecture = { media: undefined, essai: undefined, panne: undefined, tour: 0, phase: 'repos', joue: false, position: 0, duree: 0, charge: 0, muet: false, audio: [], sousTitres: [], surTele: false, vitesse: 1, images: [], imageMax: undefined, image: undefined };

export interface Pilote {
  charger: (essai: Essai, depart: number) => void;
  lire: () => void;
  pause: () => void;
  aller: (secondes: number) => void;
  audio: (cle: string) => void;
  sousTitre: (cle: string | undefined) => void;
  muet: (oui: boolean) => void;
  /** Pendant la lecture ; à chaque chargement, le pilote relit la vitesse et la définition dans l’état. */
  vitesse: (v: number) => void;
  image: (max: Taille | undefined) => void;
  vider: () => void;
}

export type Signal =
  | { type: 'pret' | 'attente' | 'fin' | 'erreur' }
  | { type: 'temps'; position: number; charge: number; duree: number }
  | { type: 'joue'; oui: boolean }
  | { type: 'pistes'; audio: Piste[]; sousTitres: Piste[] }
  | { type: 'images'; images: Taille[]; image?: Taille }
  | { type: 'tele'; oui: boolean };

/** Taille d’image, en points. */
export interface Taille {
  largeur: number;
  hauteur: number;
}

/** Langues choisies la dernière fois ; `textes: null` : sans sous-titres. */
export interface Langues {
  audio?: string;
  textes?: string | null;
}

export interface Dehors {
  pilote: (moteur: Moteur) => Pilote;
  essais: (media: Media) => Essai[];
  /** Demande au serveur ce qu’il répond pour cette adresse ; 0 s’il se tait. */
  sonder: (essai: Essai) => Promise<number>;
  publier: (etat: EtatLecture) => void;
  noter: (media: Media, position: number, duree: number) => void;
  langues: () => Langues;
  retenirLangues?: (l: Langues) => void;
}

/** Sans aucun mouvement pendant ce temps, la vidéo est considérée comme en panne. */
const FIGE: Record<Media['genre'], number> = { direct: 15_000, film: 30_000, episode: 30_000, rejeu: 30_000 };
const PAS_DE_NOTE = 5_000;

export function creerSeance(dehors: Dehors) {
  let etat = AU_REPOS;
  let liste: Essai[] = [];
  let rang = 0;
  let reprises = 0;
  /** Cet essai a déjà montré de l’image. */
  let aLu = false;
  /** Une panne est en cours de traitement : les signaux ne comptent plus. */
  let sourd = true;
  let ouverture = 0;
  let relance: ReturnType<typeof setTimeout> | undefined;
  let garde: ReturnType<typeof setInterval> | undefined;
  let mouvement = 0;
  let dernierTour = 0;
  let depuis = 0;
  let note = 0;
  let cible: { position: number; jusque: number } | undefined;
  const langues = { audio: false, textes: false };

  const mettre = (e: Partial<EtatLecture>) => dehors.publier((etat = { ...etat, ...e }));
  const pilote = () => (etat.essai ? dehors.pilote(etat.essai.moteur) : undefined);
  const enDirect = () => etat.media?.genre === 'direct';

  function noter(position = etat.position) {
    note = Date.now();
    if (etat.media && aLu && etat.duree > 0) dehors.noter(etat.media, position, etat.duree);
  }

  function arreter() {
    clearTimeout(relance);
    clearInterval(garde);
    sourd = true;
  }

  function surveiller() {
    clearInterval(garde);
    dernierTour = mouvement = Date.now();
    garde = setInterval(() => {
      const t = Date.now();
      // Après une veille de l’iPhone, l’absence de mouvement ne veut rien dire.
      if (t - dernierTour > 5_000 || !etat.joue) mouvement = t;
      dernierTour = t;
      if (etat.media && t - mouvement > FIGE[etat.media.genre]) echouer();
    }, 1_000);
  }

  function lancer() {
    const essai = liste[rang];
    if (!essai) return void renoncer();
    const ancien = etat.essai;
    if (ancien && ancien.moteur !== essai.moteur) dehors.pilote(ancien.moteur).vider();
    depuis = 0;
    cible = undefined;
    langues.audio = langues.textes = false;
    sourd = false;
    mettre({ essai, tour: etat.tour + 1, phase: 'chargement', panne: undefined, audio: [], sousTitres: [], images: [], image: undefined });
    const p = dehors.pilote(essai.moteur);
    p.muet(etat.muet);
    p.charger(essai, enDirect() ? 0 : etat.position);
    surveiller();
  }

  function echouer() {
    const suite = apresErreur({ direct: enDirect(), aLu, reprises, rang, nombre: liste.length });
    arreter();
    if (!suite) return void renoncer();
    if (suite.rang !== rang) aLu = false;
    rang = suite.rang;
    reprises = suite.reprises;
    mettre({ phase: 'chargement' });
    relance = setTimeout(lancer, suite.attente);
  }

  async function renoncer() {
    const { media } = etat;
    if (!media) return;
    arreter();
    pilote()?.vider();
    const celle = ouverture;
    const premier = liste[0];
    const v = media.versions[0];
    const format = v?.ext ?? /\.(\w{2,4})(?:\?|$)/.exec(v?.adresse ?? '')?.[1] ?? (media.genre === 'direct' ? 'ts' : undefined);
    const panne = direPanne(media.genre, premier ? { code: await dehors.sonder(premier) } : v && format ? { format, airplay: media.airplay || etat.surTele } : {});
    if (celle === ouverture) mettre({ phase: 'panne', panne, joue: false, essai: undefined });
  }

  function mettreLangues(audio: Piste[], sousTitres: Piste[]) {
    const voulues = dehors.langues();
    if (!langues.audio && voulues.audio) {
      const p = audio.find((x) => dansLaLangue(x.langue, voulues.audio ?? ''));
      if (p) langues.audio = true;
      if (p && !p.active) pilote()?.audio(p.cle);
    }
    if (langues.textes || voulues.textes === undefined) return;
    if (voulues.textes === null) {
      if (sousTitres.some((x) => x.active)) pilote()?.sousTitre(undefined);
      return;
    }
    const t = sousTitres.find((x) => dansLaLangue(x.langue, voulues.textes ?? ''));
    if (t) langues.textes = true;
    if (t && !t.active) pilote()?.sousTitre(t.cle);
  }

  function avancer({ position, charge, duree }: Extract<Signal, { type: 'temps' }>) {
    const t = Date.now();
    // Juste après un saut, le lecteur donne encore l’ancienne position.
    if (cible && t < cible.jusque && Math.abs(position - cible.position) > 3) return;
    cible = undefined;
    const bouge = Math.abs(position - etat.position) > 0.05;
    if (bouge) {
      mouvement = t;
      depuis ||= t;
      aLu = true;
      if (t - depuis > 10_000) reprises = 0;
    }
    const total = duree > 0 && Number.isFinite(duree) && !enDirect() ? duree : etat.duree;
    mettre({ position, charge, duree: total, ...(bouge && etat.joue && etat.phase === 'chargement' ? { phase: 'lecture' } : {}) });
    if (t - note >= PAS_DE_NOTE) noter();
  }

  function finir() {
    if (enDirect()) return echouer(); // un direct n’a pas de fin : le serveur a coupé
    noter(etat.duree);
    arreter();
    mettre({ phase: 'fin', joue: false, position: etat.duree });
  }

  const seance = {
    ouvrir(media: Media, { muet = false }: { muet?: boolean } = {}) {
      noter();
      arreter();
      ouverture++;
      // La vitesse choisie vaut pour toute la série, pas pour le film d’après.
      const vitesse = memeOeuvre(etat.media, media) ? etat.vitesse : 1;
      liste = dehors.essais(media);
      rang = reprises = 0;
      aLu = false;
      note = Date.now();
      mettre({ ...AU_REPOS, essai: etat.essai, tour: etat.tour, surTele: etat.surTele, vitesse, media, muet, joue: true, phase: 'chargement', position: media.depart ?? 0 });
      lancer();
    },

    fermer() {
      if (!etat.media) return;
      noter();
      arreter();
      ouverture++;
      pilote()?.vider();
      aLu = false;
      mettre({ ...AU_REPOS, tour: etat.tour });
    },

    basculer() {
      if (etat.phase === 'panne') return seance.reessayer();
      if (etat.phase === 'fin') {
        mettre({ joue: true, position: 0 });
        return lancer();
      }
      mettre({ joue: !etat.joue });
      if (etat.joue) return pilote()?.lire();
      pilote()?.pause();
      noter();
    },

    reessayer() {
      rang = reprises = 0;
      aLu = false;
      mettre({ joue: true });
      lancer();
    },

    /** Reprend le direct là où il en est vraiment. */
    versDirect() {
      mettre({ joue: true });
      lancer();
    },

    aller(secondes: number) {
      if (!etat.media || enDirect()) return;
      const position = Math.max(0, Math.min(etat.duree || Infinity, secondes));
      cible = { position, jusque: Date.now() + 1_500 };
      mouvement = Date.now();
      const etaitFinie = etat.phase === 'fin';
      mettre({ position });
      if (!etaitFinie) return pilote()?.aller(position);
      mettre({ joue: true });
      lancer();
    },

    sauter: (secondes: number) => seance.aller(etat.position + secondes),

    couperSon(muet: boolean) {
      mettre({ muet });
      pilote()?.muet(muet);
    },

    choisirAudio(cle: string) {
      langues.audio = true;
      pilote()?.audio(cle);
      const p = etat.audio.find((x) => x.cle === cle);
      mettre({ audio: etat.audio.map((x) => ({ ...x, active: x === p })) });
      if (p?.langue) dehors.retenirLangues?.({ audio: p.langue });
    },

    choisirSousTitre(cle: string | undefined) {
      langues.textes = true;
      pilote()?.sousTitre(cle);
      const p = etat.sousTitres.find((x) => x.cle === cle);
      mettre({ sousTitres: etat.sousTitres.map((x) => ({ ...x, active: x === p })) });
      if (!p || p.langue) dehors.retenirLangues?.({ textes: p?.langue ?? null });
    },

    choisirVitesse(vitesse: number) {
      if (!etat.media || enDirect()) return;
      mettre({ vitesse });
      pilote()?.vitesse(vitesse);
    },

    choisirImage(imageMax: Taille | undefined) {
      mettre({ imageMax });
      pilote()?.image(imageMax);
    },

    /** La même vidéo dans une autre version, au même endroit. */
    changerVersion(choisie: Version) {
      if (etat.media) seance.ouvrir({ ...etat.media, choisie, depart: etat.position }, { muet: etat.muet });
    },

    /** Ce que dit le pilote de la vidéo en cours. */
    signaler(s: Signal) {
      if (s.type === 'tele') return mettre({ surTele: s.oui });
      if (!etat.media || sourd) return;
      switch (s.type) {
        case 'pret':
          return mettre({ phase: 'lecture' });
        case 'attente':
          return mettre({ phase: 'chargement' });
        case 'temps':
          return avancer(s);
        case 'joue':
          if (s.oui === etat.joue) return;
          mettre({ joue: s.oui });
          return s.oui ? undefined : noter();
        case 'pistes':
          mettre({ audio: s.audio, sousTitres: s.sousTitres });
          return mettreLangues(s.audio, s.sousTitres);
        case 'images':
          return mettre({ images: s.images, image: s.image });
        case 'fin':
          return finir();
        case 'erreur':
          return echouer();
      }
    },
  };
  return seance;
}
export type Seance = ReturnType<typeof creerSeance>;
