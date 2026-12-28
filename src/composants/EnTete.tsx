import { BlurView } from 'expo-blur';
import type { ReactNode } from 'react';
import { StyleSheet, View } from 'react-native';
import Animated, { interpolate, useAnimatedProps, useAnimatedStyle, type SharedValue } from 'react-native-reanimated';
import { MARGE } from '@/theme';
import { useMarges } from './marges';
import { Texte } from './Texte';

const FlouAnime = Animated.createAnimatedComponent(BlurView);

interface Props {
  /** Défilement de la page ; l’en-tête se voile entre `de` et `de` + 60. */
  defilement: SharedValue<number>;
  de?: number;
  /** Hauteur sous l’heure et l’îlot. */
  hauteur?: number;
  /** Titre qui apparaît avec le voile. */
  titre?: string;
  children?: ReactNode;
}

/** Haut de page transparent, qui devient flou quand le contenu passe dessous. */
export function EnTete({ defilement, de = 0, hauteur = 58, titre, children }: Props) {
  const { top } = useMarges();
  const part = (y: number) => {
    'worklet';
    return interpolate(y, [de, de + 60], [0, 1], 'clamp');
  };
  const flou = useAnimatedProps(() => ({ intensity: part(defilement.get()) * 62 }));
  const voile = useAnimatedStyle(() => ({ opacity: part(defilement.get()) }));
  return (
    <View pointerEvents="box-none" style={[styles.entete, { height: top + hauteur }]}>
      <View pointerEvents="none" style={StyleSheet.absoluteFill}>
        <FlouAnime animatedProps={flou} tint="dark" style={StyleSheet.absoluteFill} />
        <Animated.View style={[StyleSheet.absoluteFill, styles.voile, voile]} />
        {titre ? (
          <Animated.View style={[styles.titre, { top }, voile]}>
            <Texte gras={600} ligne={46} centre uneLigne>
              {titre}
            </Texte>
          </Animated.View>
        ) : null}
      </View>
      <View pointerEvents="box-none" style={[styles.barre, { top }]}>
        {children}
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  entete: { position: 'absolute', top: 0, left: 0, right: 0 },
  voile: { backgroundColor: 'rgba(16,17,21,.5)', borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: 'rgba(255,255,255,.1)' },
  titre: { position: 'absolute', left: 78, right: 78, height: 46 },
  barre: { position: 'absolute', left: MARGE, right: MARGE, height: 46, flexDirection: 'row', alignItems: 'center', gap: 10 },
});
