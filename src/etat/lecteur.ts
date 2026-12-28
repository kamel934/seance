/** La vidéo en cours : une seule à la fois, partagée entre l’aperçu du direct et le plein écran. */
import { createVideoPlayer, type AudioTrack, type SubtitleTrack, type VideoPlayer, type VideoView } from 'expo-video';
import { useEffect } from 'react';
import { AppState, Platform } from 'react-native';
import { create } from 'zustand';
import { essais, nomLangue, type Essai } from '@/domaine/lecture';
import { AU_REPOS, creerSeance, type EtatLecture, type Media, type Pilote, type Piste, type Taille } from '@/domaine/seance';
import { usePreferences } from './preferences';
import { useSources } from './sources';
import { essaisLocaux } from './telechargements';
import { AVEC_VLC, petiteFenetreVlc, piloteVlc } from './vlc';

export const useLecteur = create<EtatLecture>()(() => AU_REPOS);

function essaisDe(m: Media): Essai[] {
  const vlc = AVEC_VLC && !m.airplay && !useLecteur.getState().surTele;
  if (!m.adresse) return m.genre === 'rejeu' ? [] : [...essaisLocaux(m, vlc), ...essais(m.genre, m.versions, useSources.getState().sources, vlc, m.choisie)];
  const version = m.versions[0] ?? { source: '' };
  const apple: Essai = { adresse: m.adresse, moteur: 'apple', hls: true, version };
  return vlc ? [apple, { adresse: m.adresse.replace(/\.m3u8$/, '.ts'), moteur: 'vlc', hls: false, version }] : [apple];
}

async function sonder({ adresse, entetes }: Essai): Promise<number> {
  const arret = new AbortController();
  const minuterie = setTimeout(() => arret.abort(), 6_000);
  try {
    return (await fetch(adresse, { signal: arret.signal, headers: { ...entetes, Range: 'bytes=0-1' } })).status;
  } catch {
    return 0;
  } finally {
    clearTimeout(minuterie);
    arret.abort();
  }
}

export const lecteur = creerSeance({
  pilote: (moteur) => (moteur === 'vlc' ? piloteVlc : piloteApple),
  essais: essaisDe,
  sonder,
  publier: (etat) => useLecteur.setState(etat, true),
  noter: ({ repere, suivant }, position, duree) => repere && usePreferences.getState().noter(repere, position, duree, suivant),
  langues: () => {
    const { langueAudio, langueTextes } = usePreferences.getState();
    return { audio: langueAudio, textes: langueTextes };
  },
  retenirLangues: ({ audio, textes }) => usePreferences.setState({ ...(audio !== undefined && { langueAudio: audio }), ...(textes !== undefined && { langueTextes: textes }) }),
});

// ─── Le lecteur d’Apple ──────────────────────────────────────────────────────

let apple: VideoPlayer | undefined;
/** Les signaux concernent bien la vidéo demandée, et non la précédente. */
let branche = false;
let demande = 0;
let depart = 0;
let vue: VideoView | null = null;

const meme = (a: AudioTrack | SubtitleTrack, b: AudioTrack | SubtitleTrack | null) => !!b && a.id === b.id && a.language === b.language && a.label === b.label;
const decrire = (l: (AudioTrack | SubtitleTrack)[], active: AudioTrack | SubtitleTrack | null): Piste[] => l.map((t, i) => ({ cle: String(i), nom: nomLangue(t.language ?? '', t.name ?? t.label ?? '', i + 1), langue: t.language ?? '', active: meme(t, active) }));

/** Une vidéo en qualité variable annonce la même définition à plusieurs débits. */
function definitions(p: VideoPlayer): Taille[] {
  const tailles = new Map(p.availableVideoTracks.filter((t) => t.size.width > 0).map((t) => [t.size.height, { largeur: t.size.width, hauteur: t.size.height }]));
  return tailles.size > 1 ? [...tailles.values()].sort((a, b) => b.hauteur - a.hauteur) : [];
}

export function lecteurApple(): VideoPlayer {
  if (apple) return apple;
  const p = (apple = createVideoPlayer(null));
  p.timeUpdateEventInterval = 0.5;
  p.allowsExternalPlayback = true;
  p.staysActiveInBackground = true;
  p.showNowPlayingNotification = true;

  const pistes = () => branche && lecteur.signaler({ type: 'pistes', audio: decrire(p.availableAudioTracks, p.audioTrack), sousTitres: decrire(p.availableSubtitleTracks, p.subtitleTrack) });
  p.addListener('sourceChange', ({ source }) => {
    if (source) branche = true;
  });
  p.addListener('statusChange', ({ status }) => {
    if (!branche) return;
    if (status === 'readyToPlay') commencer();
    else if (status === 'loading') lecteur.signaler({ type: 'attente' });
    else if (status === 'error') lecteur.signaler({ type: 'erreur' });
  });
  p.addListener('timeUpdate', ({ currentTime, bufferedPosition }) => {
    // −1 : le lecteur n’a plus de vidéo, sa position ne veut rien dire.
    if (branche && !depart && bufferedPosition >= 0) lecteur.signaler({ type: 'temps', position: currentTime, charge: bufferedPosition, duree: p.duration });
  });
  p.addListener('playingChange', ({ isPlaying }) => {
    if (!branche) return;
    if (isPlaying) return lecteur.signaler({ type: 'joue', oui: true });
    // Un manque de réseau arrête aussi l’image : seule une vraie pause dure avec une vidéo prête.
    const celle = demande;
    setTimeout(() => {
      if (celle === demande && branche && !p.playing && p.status === 'readyToPlay') lecteur.signaler({ type: 'joue', oui: false });
    }, 300);
  });
  p.addListener('playToEnd', () => branche && lecteur.signaler({ type: 'fin' }));
  let bascule: ReturnType<typeof setTimeout> | undefined;
  p.addListener('isExternalPlaybackActiveChange', ({ isExternalPlaybackActive: oui }) => {
    clearTimeout(bascule);
    // D’une vidéo à la suivante, AirPlay s’interrompt un instant.
    bascule = setTimeout(() => lecteur.signaler({ type: 'tele', oui }), oui ? 0 : 1_500);
  });
  p.addListener('availableAudioTracksChange', pistes);
  p.addListener('availableSubtitleTracksChange', pistes);
  const images = () => {
    const taille = p.videoTrack?.size;
    if (branche) lecteur.signaler({ type: 'images', images: definitions(p), image: taille?.width ? { largeur: taille.width, hauteur: taille.height } : undefined });
  };
  p.addListener('sourceLoad', images);
  p.addListener('videoTrackChange', images);
  p.addListener('audioTrackChange', pistes);
  p.addListener('subtitleTrackChange', pistes);
  return p;
}

/** Vitesse et définition voulues. Les changer relance parfois la lecture : on ne touche qu’à ce qui diffère. */
function accorder(p: VideoPlayer) {
  const { vitesse, imageMax, joue } = useLecteur.getState();
  if ((p.maxResolution?.height ?? 0) !== (imageMax?.hauteur ?? 0)) p.maxResolution = imageMax ? { width: imageMax.largeur, height: imageMax.hauteur } : null;
  if (p.playbackRate === vitesse) return;
  p.playbackRate = vitesse;
  if (!joue) p.pause();
}

/** La vidéo est prête : on se place où il faut, puis on lance. */
function commencer() {
  const p = lecteurApple();
  if (depart) p.currentTime = depart;
  depart = 0;
  accorder(p);
  if (useLecteur.getState().joue) p.play();
  lecteur.signaler({ type: 'pret' });
}

const piloteApple: Pilote = {
  charger(essai, d) {
    const p = lecteurApple();
    const celle = ++demande;
    const { media } = useLecteur.getState();
    branche = false;
    depart = d > 1 ? d : 0;
    // Le lecteur du navigateur garde l’état de la vidéo précédente.
    if (Platform.OS === 'web') (p as unknown as { status: string }).status = 'loading';
    const source = { uri: essai.adresse, headers: essai.entetes, contentType: essai.hls ? ('hls' as const) : ('auto' as const), metadata: { title: media?.titre, artist: media?.sousTitre, artwork: media?.image } };
    p.replaceAsync(source).then(
      () => {
        if (celle !== demande) return;
        accorder(p);
        if (useLecteur.getState().joue) p.play();
        // Si le changement de vidéo n’a pas été annoncé, on n’attend pas plus longtemps.
        setTimeout(() => {
          if (celle !== demande || branche) return;
          branche = true;
          if (p.status === 'readyToPlay') commencer();
          else if (p.status === 'error') lecteur.signaler({ type: 'erreur' });
        }, 1_500);
      },
      () => {
        if (celle === demande) lecteur.signaler({ type: 'erreur' });
      },
    );
  },
  lire: () => lecteurApple().play(),
  pause: () => lecteurApple().pause(),
  aller(t) {
    // Pas encore prête : elle commencera directement là.
    if (depart) depart = t;
    else lecteurApple().currentTime = t;
  },
  audio: (cle) => void (lecteurApple().audioTrack = lecteurApple().availableAudioTracks[Number(cle)] ?? null),
  sousTitre: (cle) => void (lecteurApple().subtitleTrack = cle === undefined ? null : (lecteurApple().availableSubtitleTracks[Number(cle)] ?? null)),
  muet: (oui) => void (lecteurApple().muted = oui),
  vitesse: () => accorder(lecteurApple()),
  image: () => accorder(lecteurApple()),
  vider() {
    demande++;
    branche = false;
    lecteurApple().pause();
    lecteurApple().replaceAsync(null).catch(() => undefined);
  },
};

/** La vue vidéo vient d’apparaître à l’écran ; rend de quoi l’oublier. */
export function monterVue(v: VideoView | null): () => void {
  vue = v;
  const { joue, essai } = useLecteur.getState();
  if (joue && essai?.moteur === 'apple') lecteurApple().play();
  return () => {
    if (vue === v) vue = null;
  };
}

/** Image dans l’image. */
export function petiteFenetre() {
  if (useLecteur.getState().essai?.moteur === 'vlc') petiteFenetreVlc();
  else vue?.startPictureInPicture().catch(() => undefined);
}

// ─── Qui regarde ? ───────────────────────────────────────────────────────────

let spectateurs = 0;
let fermeture: ReturnType<typeof setTimeout> | undefined;

/** Ferme la vidéo si plus personne ne la regarde ; l’écran suivant a un instant pour prendre le relais. */
function quitterLaSalle() {
  clearTimeout(fermeture);
  fermeture = setTimeout(() => {
    if (!spectateurs && !useLecteur.getState().surTele) lecteur.fermer();
  }, 500);
}

/** Garde la vidéo ouverte tant qu’un écran la montre, ici ou sur la télé. */
export function tenir(): () => void {
  spectateurs++;
  clearTimeout(fermeture);
  return () => {
    spectateurs--;
    quitterLaSalle();
  };
}
useLecteur.subscribe((e, avant) => {
  if (avant.surTele && !e.surTele) quitterLaSalle();
});
export const useTenir = () => useEffect(tenir, []);

/** Un aperçu muet n’a rien à faire quand l’appli n’est plus à l’écran. */
let enVeille = false;
AppState.addEventListener('change', (etat) => {
  const { media, muet, joue } = useLecteur.getState();
  if (etat === 'background' && media?.genre === 'direct' && muet && joue) {
    enVeille = true;
    lecteur.basculer();
  } else if (etat === 'active' && enVeille) {
    enVeille = false;
    if (useLecteur.getState().media) lecteur.versDirect();
  }
});
