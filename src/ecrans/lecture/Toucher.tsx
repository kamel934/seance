import * as Haptics from 'expo-haptics';
import { LinearGradient } from 'expo-linear-gradient';
import { useEffect, useState } from 'react';
import { StyleSheet, useWindowDimensions, View } from 'react-native';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import Animated, { FadeIn, FadeOut, runOnJS } from 'react-native-reanimated';
import { Icone } from '@/composants/Icone';
import { Texte } from '@/composants/Texte';

interface Props {
  onToucher: () => void;
  /** Avancer ou reculer, en secondes ; absent pour le direct. */
  onSauter?: (secondes: number) => void;
  /** Glisser vers le haut (1) ou vers le bas (-1), pour changer de chaîne. */
  onGlisser?: (sens: 1 | -1) => void;
  onRemplir: (oui: boolean) => void;
}

/**
 * Gestes sur l’image : toucher pour les commandes, toucher deux fois un côté pour sauter dix secondes,
 * glisser pour changer de chaîne, écarter les doigts pour remplir l’écran.
 */
export function Toucher({ onToucher, onSauter, onGlisser, onRemplir }: Props) {
  const { width } = useWindowDimensions();
  const [saut, setSaut] = useState<{ secondes: number }>();
  useEffect(() => {
    if (!saut) return;
    const minuterie = setTimeout(() => setSaut(undefined), 700);
    return () => clearTimeout(minuterie);
  }, [saut]);

  const sauter = (x: number) => {
    const sens = x < width * 0.4 ? -1 : x > width * 0.6 ? 1 : 0;
    if (!sens || !onSauter) return onToucher();
    onSauter(sens * 10);
    void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light).catch(() => undefined);
    setSaut((s) => ({ secondes: s && Math.sign(s.secondes) === sens ? s.secondes + sens * 10 : sens * 10 }));
  };
  const ajuster = (echelle: number) => {
    if (echelle > 1.12) onRemplir(true);
    else if (echelle < 0.9) onRemplir(false);
  };

  const double = Gesture.Tap()
    .numberOfTaps(2)
    .maxDelay(240)
    .onEnd((e, reussi) => {
      if (reussi) runOnJS(sauter)(e.x);
    });
  const simple = Gesture.Tap().onEnd((_e, reussi) => {
    if (reussi) runOnJS(onToucher)();
  });
  const pincer = Gesture.Pinch().onEnd((e) => runOnJS(ajuster)(e.scale));
  const zapper = Gesture.Pan()
    .enabled(!!onGlisser)
    .maxPointers(1)
    .activeOffsetY([-30, 30])
    .failOffsetX([-40, 40])
    .onEnd((e) => {
      if (onGlisser && Math.abs(e.translationY) > 60) runOnJS(onGlisser)(e.translationY < 0 ? 1 : -1);
    });
  const gestes = Gesture.Race(pincer, zapper, onSauter ? Gesture.Exclusive(double, simple) : simple);

  return (
    <GestureDetector gesture={gestes}>
      <View accessible accessibilityRole="button" accessibilityLabel="Afficher ou masquer les commandes" onAccessibilityTap={onToucher} style={StyleSheet.absoluteFill}>
        {saut && (
          <Animated.View entering={FadeIn.duration(120)} exiting={FadeOut.duration(220)} style={[styles.saut, saut.secondes < 0 ? { left: 0 } : { right: 0 }, { width: width * 0.38 }]}>
            <LinearGradient colors={['rgba(0,0,0,.5)', 'transparent']} start={{ x: saut.secondes < 0 ? 0.2 : 0.8, y: 0 }} end={{ x: saut.secondes < 0 ? 1 : 0, y: 0 }} style={StyleSheet.absoluteFill} />
            <Icone nom={saut.secondes < 0 ? 'back10' : 'fwd10'} taille={44} trait={1.6} />
            <Texte taille={17} gras={600}>
              {Math.abs(saut.secondes)} secondes
            </Texte>
          </Animated.View>
        )}
      </View>
    </GestureDetector>
  );
}

const styles = StyleSheet.create({ saut: { position: 'absolute', top: 0, bottom: 0, alignItems: 'center', justifyContent: 'center', gap: 8 } });
