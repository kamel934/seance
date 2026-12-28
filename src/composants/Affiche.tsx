import { Image } from 'expo-image';
import { LinearGradient } from 'expo-linear-gradient';
import { useState } from 'react';
import { StyleSheet, View } from 'react-native';
import { aLaTaille, teinte } from '@/domaine/images';
import { Appui } from './Appui';
import { Barre } from './Barre';
import { Pastille } from './Pastille';
import { Texte } from './Texte';

interface Props {
  titre: string;
  annee?: number;
  image?: string;
  largeur: number;
  /** Posée sur l’image : « S2 É5 ». */
  pastille?: string;
  /** Part déjà vue, de 0 à 1. */
  vu?: number;
  onPress?: () => void;
  onLongPress?: () => void;
}

/** Affiche au format 2:3. Sans image, le titre est écrit sur un fond de couleur. */
export function Affiche({ titre, annee, image, largeur, pastille, vu = 0, onPress, onLongPress }: Props) {
  const hauteur = Math.round(largeur * 1.5);
  const cadre = { width: largeur, height: hauteur };
  return (
    <Appui nom={[titre, annee, pastille].filter(Boolean).join(', ')} onPress={onPress} onLongPress={onLongPress} style={[styles.cadre, cadre]}>
      <ImageAffiche titre={titre} annee={annee} image={image} largeur={largeur} />
      {pastille && (
        <View style={styles.pastille}>
          <Pastille nom={pastille} />
        </View>
      )}
      {vu > 0 && (
        <LinearGradient colors={['transparent', 'rgba(0,0,0,.66)']} style={styles.bas}>
          <Barre part={vu} />
        </LinearGradient>
      )}
    </Appui>
  );
}

/** L’image seule, pour les endroits où l’affiche ne se touche pas. */
export function ImageAffiche({ titre, annee, image, largeur }: Pick<Props, 'titre' | 'annee' | 'image' | 'largeur'>) {
  const [ratee, setRatee] = useState<string>();
  const visible = image && ratee !== image;
  const grand = largeur > 180;
  return (
    <View style={[StyleSheet.absoluteFill, { backgroundColor: teinte(titre) }]}>
      {visible ? (
        <Image source={aLaTaille(image, grand ? 'affiche' : 'vignette')} recyclingKey={image} contentFit="cover" transition={160} onError={() => setRatee(image)} style={StyleSheet.absoluteFill} />
      ) : (
        <LinearGradient colors={['rgba(255,255,255,.2)', 'rgba(255,255,255,0)']} start={{ x: 0.2, y: 0 }} end={{ x: 0.7, y: 0.62 }} style={[StyleSheet.absoluteFill, grand ? styles.sansGrand : styles.sans]}>
          <Texte taille={grand ? 30 : 18} ligne={grand ? 34 : 21} gras={700} serre={-0.4} numberOfLines={5} maxFontSizeMultiplier={1}>
            {titre}
          </Texte>
          {annee ? (
            <Texte taille={grand ? 17 : 14} couleur="rgba(255,255,255,.8)" maxFontSizeMultiplier={1}>
              {annee}
            </Texte>
          ) : null}
        </LinearGradient>
      )}
    </View>
  );
}

const styles = StyleSheet.create({
  pastille: { position: 'absolute', left: 7, right: 7, top: 7 },
  cadre: { borderRadius: 10, overflow: 'hidden' },
  bas: { position: 'absolute', left: 0, right: 0, bottom: 0, height: 40, justifyContent: 'flex-end', paddingHorizontal: 10, paddingBottom: 9 },
  sans: { paddingVertical: 13, paddingHorizontal: 11, justifyContent: 'space-between' },
  sansGrand: { paddingVertical: 20, paddingHorizontal: 18, justifyContent: 'space-between' },
});
