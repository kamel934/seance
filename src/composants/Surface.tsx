import { VideoView } from 'expo-video';
import { useEffect, useRef } from 'react';
import { StyleSheet, type StyleProp, type ViewStyle } from 'react-native';
import { lecteurApple, monterVue, useLecteur } from '@/etat/lecteur';
import { VueVlc } from './VueVlc';

export interface ProprietesVideo {
  style?: StyleProp<ViewStyle>;
  /** Occupe tout l’écran, quitte à rogner l’image. */
  remplir?: boolean;
}

/** L’image de la vidéo en cours, sans aucun bouton. */
export function Surface(props: ProprietesVideo) {
  const moteur = useLecteur((e) => e.essai?.moteur);
  const tour = useLecteur((e) => e.tour);
  return moteur === 'vlc' ? <VueVlc key={tour} {...props} /> : <VueApple {...props} />;
}

function VueApple({ style, remplir }: ProprietesVideo) {
  const vue = useRef<VideoView>(null);
  const muet = useLecteur((e) => e.muet);
  useEffect(() => monterVue(vue.current), []);
  return <VideoView ref={vue} player={lecteurApple()} nativeControls={false} contentFit={remplir ? 'cover' : 'contain'} allowsPictureInPicture startsPictureInPictureAutomatically={!muet} playsInline pointerEvents="none" style={[styles.pleine, style]} />;
}

/** Une vidéo a une taille à elle : sans cela, elle déborderait de son cadre dans un navigateur. */
const styles = StyleSheet.create({ pleine: { width: '100%', height: '100%' } });
