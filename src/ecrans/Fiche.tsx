import { Image } from 'expo-image';
import { LinearGradient } from 'expo-linear-gradient';
import type { ReactNode } from 'react';
import { StyleSheet, useWindowDimensions, View } from 'react-native';
import Animated, { useAnimatedScrollHandler, useSharedValue } from 'react-native-reanimated';
import { ImageAffiche } from '@/composants/Affiche';
import { BoutonDiffusion } from '@/composants/BoutonDiffusion';
import { EnTete } from '@/composants/EnTete';
import { Fondu } from '@/composants/Fondu';
import { Icone } from '@/composants/Icone';
import { useMarges } from '@/composants/marges';
import { Texte } from '@/composants/Texte';
import { useCouleur } from '@/composants/useCouleur';
import { BoutonVerre } from '@/composants/Verre';
import { Etiquette } from '@/composants/Vitrine';
import { aLaTaille } from '@/domaine/images';
import { MARGE } from '@/theme';
import { aller } from './aller';

interface Props {
  titre: string;
  annee?: number;
  affiche?: string;
  fond?: string;
  /** La fiche du serveur est arrivée : on sait s’il y a une grande image. */
  connue: boolean;
  infos: string[];
  note?: number;
  etiquettes: string[];
  children: ReactNode;
}

/** Haut commun aux fiches de films et de séries : image, titre, informations. */
export function Fiche({ titre, annee, affiche, fond, connue, infos, note, etiquettes, children }: Props) {
  const { width, height } = useWindowDimensions();
  const { top, bottom } = useMarges();
  const couleur = useCouleur(affiche);
  const defilement = useSharedValue(0);
  const defiler = useAnimatedScrollHandler((e) => {
    defilement.set(e.contentOffset.y);
  });
  const hautImage = Math.round(height * 0.62);
  const bas = Math.round(height * 0.47);
  // Sans grande image, l’affiche entière est posée sur son reflet flou.
  const centree = !fond && connue;
  return (
    <View style={[styles.page, { backgroundColor: couleur }]}>
      <LinearGradient colors={['rgba(12,13,16,0)', 'rgba(12,13,16,.5)']} locations={[0.3, 1]} style={StyleSheet.absoluteFill} />
      <Animated.ScrollView onScroll={defiler} scrollEventThrottle={16} showsVerticalScrollIndicator={false} contentInsetAdjustmentBehavior="never" contentContainerStyle={{ paddingBottom: bottom + 26 }}>
        <Fondu de={fond ? 0.42 : 0.3} a={0.95} style={[styles.image, { height: hautImage }]}>
          {fond ? (
            <Image source={aLaTaille(fond, 'fond')} contentFit="cover" transition={260} style={{ width, height: hautImage }} />
          ) : affiche ? (
            <Image source={aLaTaille(affiche, 'vignette')} blurRadius={36} contentFit="cover" style={{ position: 'absolute', top: -50, left: -50, width: width + 100, height: hautImage + 90 }} />
          ) : null}
          <LinearGradient colors={['rgba(0,0,0,.4)', 'transparent']} style={styles.haut} />
        </Fondu>
        <View style={{ height: bas, justifyContent: 'flex-end', paddingHorizontal: MARGE }}>
          {centree ? (
            <View style={styles.affiche}>
              <ImageAffiche titre={titre} annee={annee} image={affiche} largeur={206} />
            </View>
          ) : (
            <Texte taille={36} ligne={39} gras={700} serre={-1} numberOfLines={4} accessibilityRole="header" style={styles.titre}>
              {titre}
            </Texte>
          )}
        </View>
        {centree && (
          <Texte taille={28} ligne={33} gras={700} serre={-0.7} centre accessibilityRole="header" style={styles.titreCentre}>
            {titre}
          </Texte>
        )}
        <View style={[styles.infos, centree && styles.centre]}>
          {infos.map((i) => (
            <Texte key={i} taille={16} ligne={20} gras={500}>
              {i}
            </Texte>
          ))}
          {note ? (
            <View style={styles.note} accessibilityLabel={`Noté ${String(note).replace('.', ',')} sur 10`}>
              <Icone nom="star" taille={16} plein />
              <Texte taille={16} ligne={20} gras={500}>
                {String(note).replace('.', ',')}
              </Texte>
            </View>
          ) : null}
          <View style={styles.etiquettes}>
            {etiquettes.map((e) => (
              <Etiquette key={e} nom={e} />
            ))}
          </View>
        </View>
        {children}
      </Animated.ScrollView>
      <EnTete defilement={defilement} de={bas - top - 90} titre={titre}>
        <BoutonVerre icone="left" nom="Retour" trait={2.4} onPress={aller.retour} />
        <View style={styles.ressort} />
        <BoutonDiffusion />
      </EnTete>
    </View>
  );
}

const styles = StyleSheet.create({
  page: { flex: 1 },
  image: { position: 'absolute', top: 0, left: 0, right: 0 },
  haut: { position: 'absolute', top: 0, left: 0, right: 0, height: 150 },
  affiche: { width: 206, height: 309, borderRadius: 14, overflow: 'hidden', alignSelf: 'center', boxShadow: '0 24px 60px rgba(0,0,0,.5)' },
  titre: { textShadowColor: 'rgba(0,0,0,.4)', textShadowRadius: 18 },
  titreCentre: { marginTop: 18, marginHorizontal: MARGE },
  infos: { marginTop: 14, marginHorizontal: MARGE, flexDirection: 'row', flexWrap: 'wrap', alignItems: 'center', columnGap: 12, rowGap: 6 },
  centre: { justifyContent: 'center' },
  note: { flexDirection: 'row', alignItems: 'center', gap: 4 },
  etiquettes: { flexDirection: 'row', gap: 8 },
  ressort: { flex: 1 },
});
