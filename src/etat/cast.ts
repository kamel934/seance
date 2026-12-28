/** Le Chromecast, par le module de Google. Il n’existe que dans la version complète de l’appli, pas dans Expo Go. */
import { isRunningInExpoGo } from 'expo';
import type { Device, MediaInfo, MediaStatus } from 'react-native-google-cast';
import type { Piste } from '@/domaine/seance';
import type { Appareil, VideoTele } from '@/domaine/tele';
import { nomLangue } from '@/domaine/lecture';
import type { Google } from './cast.types';

type Module = typeof import('react-native-google-cast');

const cleDe = (s: MediaStatus | null) => (s?.mediaInfo?.customData as { cle?: string } | undefined)?.cle;
const appareil = (d: Device): Appareil => ({ id: d.deviceId, nom: d.friendlyName });

function video(v: VideoTele): MediaInfo {
  const images = v.image && /^https?:/i.test(v.image) ? [{ url: v.image }] : undefined;
  return {
    contentUrl: v.adresse,
    contentId: v.adresse,
    contentType: v.type,
    streamType: v.direct ? 'live' : 'buffered',
    metadata: { type: 'generic', title: v.titre, subtitle: v.sousTitre, images },
    customData: { cle: v.cle },
    ...(v.type.includes('mpegurl') ? { hlsSegmentFormat: 'TS', hlsVideoSegmentFormat: 'MPEG2-TS' } : {}),
  };
}

/** Temps laissé à une télé pour se libérer avant de passer à une autre. */
const LIBERATION = 10_000;

function brancher({ CastContext }: Module): Google {
  const sessions = CastContext.getSessionManager();
  const recherche = CastContext.getDiscoveryManager();
  const client = () => {
    const c = sessions.getCurrentCastSession()?.getClient();
    if (!c) throw new Error('aucune télé connectée');
    return c;
  };

  /** On quitte une télé pour une autre : ce n’est pas une coupure. */
  let change = false;

  return {
    chercher(voir) {
      const dire = (l: readonly Device[]) => voir(l.filter((d) => d.capabilities.includes('VideoOut')).map(appareil));
      const ecoute = recherche.onDevicesUpdated(dire);
      recherche.startDiscovery();
      dire(recherche.getDevices());
      return () => ecoute.remove();
    },

    async connecter(id) {
      // Google refuse une nouvelle télé tant que la précédente n’est pas libérée.
      if (sessions.getCurrentCastSession()) {
        change = true;
        let ecoute: { remove: () => void } | undefined;
        let minuterie: ReturnType<typeof setTimeout> | undefined;
        try {
          await new Promise<void>((ok, non) => {
            ecoute = sessions.onSessionEnded(() => ok());
            minuterie = setTimeout(() => non(new Error('la télé précédente ne répond pas')), LIBERATION);
            sessions.endCurrentSession(true).catch(non);
          });
        } finally {
          // Réussi ou non, la prochaine coupure en sera une vraie.
          change = false;
          clearTimeout(minuterie);
          ecoute?.remove();
        }
      }
      return sessions.startSession(id);
    },
    quitter: () => sessions.endCurrentSession(true),
    charger: async (v) => client().loadMedia({ mediaInfo: video(v), autoplay: true, startTime: v.direct ? undefined : v.depart, ...(v.vitesse === 1 ? {} : { playbackRate: v.vitesse }) }),
    lire: async () => client().play(),
    pause: async () => client().pause(),
    aller: async (position) => client().seek({ position }),
    volume: async (v) => sessions.getCurrentCastSession()?.setVolume(v),
    vitesse: async (v) => client().setPlaybackRate(v),
    pistes: async (cles) => client().setActiveTrackIds(cles.map(Number)),

    ecouter(signaler) {
      let dernier: MediaStatus | null = null;
      let arreter: (() => void) | undefined;

      const etat = (s: MediaStatus | null) => {
        const avant = dernier;
        dernier = s;
        if (!s) return;
        const cle = cleDe(s);
        const autre = cle !== cleDe(avant);
        if (cle && autre) signaler({ type: 'media', cle });
        const pistes = s.mediaInfo?.mediaTracks ?? [];
        if (pistes.length && (pistes.length !== avant?.mediaInfo?.mediaTracks?.length || s.activeTrackIds?.join() !== avant?.activeTrackIds?.join())) {
          const decrire = (type: 'audio' | 'text'): Piste[] =>
            pistes.filter((p) => p.type === type).map((p, i) => ({ cle: String(p.id), nom: nomLangue(p.language ?? '', p.name ?? '', i + 1), langue: p.language ?? '', active: !!s.activeTrackIds?.includes(p.id) }));
          signaler({ type: 'pistes', audio: decrire('audio'), sousTitres: decrire('text') });
        }
        if (!autre && s.playerState === avant?.playerState && s.idleReason === avant?.idleReason) return;
        if (s.playerState === 'playing') signaler({ type: 'etat', etat: 'joue' });
        else if (s.playerState === 'paused') signaler({ type: 'etat', etat: 'pause' });
        else if (s.playerState === 'loading' || s.playerState === 'buffering') signaler({ type: 'etat', etat: 'charge' });
        else if (s.idleReason === 'finished') signaler({ type: 'fin' });
        else if (s.idleReason === 'error') signaler({ type: 'erreur' });
      };

      const suivre = () => {
        const session = sessions.getCurrentCastSession();
        const lecture = session?.getClient();
        if (!session || !lecture) return;
        arreter?.();
        dernier = null;
        signaler({ type: 'connecte', appareil: appareil(session.device), volume: session.getVolume() });
        const temps = lecture.onMediaProgressUpdated((position, duree) => signaler({ type: 'temps', position, duree: Number.isFinite(duree) ? duree : 0 }), 1);
        let volume = session.getVolume();
        // Le module ne prévient pas de tous les changements : on relit son état, gardé à jour en mémoire.
        const relire = setInterval(() => {
          if (!session.isActive) return;
          etat(lecture.getMediaStatus());
          const v = session.getVolume();
          if (v !== volume) signaler({ type: 'volume', volume: (volume = v) });
        }, 300);
        arreter = () => {
          temps.remove();
          clearInterval(relire);
        };
      };
      const perdre = () => {
        arreter?.();
        arreter = undefined;
        if (change) return void (change = false);
        signaler({ type: 'deconnecte' });
      };
      sessions.onSessionStarted(suivre);
      sessions.onSessionResumed(suivre);
      sessions.onSessionEnded(perdre);
      sessions.onSessionStartFailed(perdre);
      sessions.onSessionResumeFailed(perdre);
      suivre();
    },
  };
}

// eslint-disable-next-line @typescript-eslint/no-require-imports -- l’importer d’office ferait planter Expo Go
export const google: Google | undefined = isRunningInExpoGo() ? undefined : brancher(require('react-native-google-cast') as Module);
