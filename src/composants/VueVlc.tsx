import type { LibVlcPlayerView, LibVlcPlayerViewRef, MediaTracks } from 'expo-libvlc-player';
import { useEffect, useRef, useState } from 'react';
import { nomLangue } from '@/domaine/lecture';
import type { Piste } from '@/domaine/seance';
import { lecteur, useLecteur } from '@/etat/lecteur';
import { brancherVlc, departVlc } from '@/etat/vlc';
import type { ProprietesVideo } from './Surface';

/** Chargé seulement ici : dans Expo Go, ce module n’existe pas. */
// eslint-disable-next-line @typescript-eslint/no-require-imports
const charger = () => (require('expo-libvlc-player') as { LibVlcPlayerView: typeof LibVlcPlayerView }).LibVlcPlayerView;

const decrire = (l: MediaTracks['audio'] | MediaTracks['subtitle']): Piste[] =>
  l.filter((t) => t.id !== -1).map((t, i) => ({ cle: String(t.id), nom: nomLangue(t.language === 'und' ? '' : t.language, t.name, i + 1), langue: t.language === 'und' ? '' : t.language, active: t.selected }));

/** Vidéo lue par VLC ; remontée à chaque chargement. */
export function VueVlc({ style, remplir }: ProprietesVideo) {
  const [Vue] = useState(charger);
  const vue = useRef<LibVlcPlayerViewRef>(null);
  const { essai, media, muet, vitesse } = useLecteur();
  const [choix, setChoix] = useState<{ audio?: number; subtitle?: number }>({});
  const [debut] = useState(departVlc);
  const temps = useRef({ position: debut, duree: 0 });
  const visible = useRef(true);

  useEffect(() => {
    const oublier = () => undefined;
    const arret = brancherVlc({
      lire: () => void vue.current?.play().catch(oublier),
      pause: () => void vue.current?.pause().catch(oublier),
      aller: (t) => void vue.current?.setTime(Math.round(t * 1000)).catch(oublier),
      audio: (cle) => setChoix((c) => ({ ...c, audio: Number(cle) })),
      sousTitre: (cle) => setChoix((c) => ({ ...c, subtitle: cle === undefined ? -1 : Number(cle) })),
      petiteFenetre: () => void vue.current?.startPictureInPicture().catch(oublier),
    });
    visible.current = true;
    return () => {
      visible.current = false;
      arret();
    };
  }, []);

  if (!essai) return null;
  const direct = media?.genre === 'direct';
  const signaler: typeof lecteur.signaler = (s) => (visible.current ? lecteur.signaler(s) : undefined);
  const dire = () => signaler({ type: 'temps', ...temps.current, charge: temps.current.position });
  const pistes = (t: MediaTracks) => signaler({ type: 'pistes', audio: decrire(t.audio), sousTitres: decrire(t.subtitle) });
  const entetes = Object.entries(essai.entetes ?? {}).flatMap(([nom, valeur]) => (/^user-agent$/i.test(nom) ? [`--http-user-agent=${valeur}`] : /^referer$/i.test(nom) ? [`--http-referrer=${valeur}`] : []));
  return (
    <Vue
      ref={vue}
      source={essai.adresse}
      options={[`--network-caching=${direct ? 1500 : 3000}`, ...entetes]}
      startTime={Math.round(debut * 1000)}
      tracks={choix}
      mute={muet}
      rate={vitesse}
      contentFit={remplir ? 'cover' : 'contain'}
      autoplay
      playInBackground={!muet}
      pictureInPicture={!muet}
      metadata={{ title: media?.titre, artist: media?.sousTitre, artworkURL: media?.image }}
      onPlaying={() => {
        signaler({ type: 'pret' });
        signaler({ type: 'joue', oui: true });
      }}
      onPaused={() => signaler({ type: 'joue', oui: false })}
      onBuffering={({ value }) => value < 1 && signaler({ type: 'attente' })}
      onTimeChanged={({ value }) => {
        temps.current.position = value / 1000;
        dire();
      }}
      onLengthChanged={({ value }) => {
        temps.current.duree = value / 1000;
      }}
      onESAdded={pistes}
      onESSelected={pistes}
      onEncounteredError={() => signaler({ type: 'erreur' })}
      onStopped={() => {
        // VLC s’arrête de la même façon à la fin d’un film et quand le serveur coupe.
        const { position, duree } = temps.current;
        signaler({ type: direct || duree - position < 15 ? 'fin' : 'erreur' });
      }}
      pointerEvents="none"
      style={style}
    />
  );
}
