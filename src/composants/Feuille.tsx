import { useEffect, useState, type ReactNode } from 'react';
import { Modal, Pressable, ScrollView, StyleSheet, useWindowDimensions, View } from 'react-native';
import { Gesture, GestureDetector, GestureHandlerRootView } from 'react-native-gesture-handler';
import Animated, { Easing, interpolate, runOnJS, useAnimatedStyle, useReducedMotion, useSharedValue, withTiming } from 'react-native-reanimated';
import { couleurs } from '@/theme';
import { Texte } from './Texte';

interface Props {
  ouverte: boolean;
  titre: string;
  detail?: string;
  onFermer: () => void;
  children: ReactNode;
}

const COURBE = Easing.bezier(0.2, 0.85, 0.25, 1);

/** Panneau qui monte du bas de l’écran ; se ferme en le tirant ou en touchant à côté. */
export function Feuille({ ouverte, titre, detail, onFermer, children }: Props) {
  const { height } = useWindowDimensions();
  const calme = useReducedMotion();
  const [montee, setMontee] = useState(ouverte);
  const y = useSharedValue(1);
  if (ouverte && !montee) setMontee(true);

  useEffect(() => {
    if (!montee) return;
    const monter = { duration: calme ? 0 : ouverte ? 320 : 200, easing: COURBE };
    y.set(
      withTiming(ouverte ? 0 : 1, monter, (fini) => {
        if (fini && !ouverte) runOnJS(setMontee)(false);
      }),
    );
  }, [ouverte, montee, calme, y]);

  const tirer = Gesture.Pan()
    .activeOffsetY(12)
    .onUpdate((e) => {
      y.set(Math.max(0, e.translationY / height));
    })
    .onEnd((e) => {
      if (e.translationY > 90 || e.velocityY > 700) runOnJS(onFermer)();
      else y.set(withTiming(0, { duration: 180 }));
    });
  const panneau = useAnimatedStyle(() => ({ transform: [{ translateY: y.get() * height }] }));
  const voile = useAnimatedStyle(() => ({ opacity: interpolate(y.get(), [0, 1], [1, 0]) }));

  if (!montee) return null;
  return (
    <Modal transparent visible animationType="none" supportedOrientations={['portrait', 'landscape']} onRequestClose={onFermer}>
      <GestureHandlerRootView style={styles.racine}>
        <Animated.View style={[StyleSheet.absoluteFill, styles.voile, voile]}>
          <Pressable accessibilityLabel="Fermer" onPress={onFermer} style={StyleSheet.absoluteFill} />
        </Animated.View>
        <GestureDetector gesture={tirer}>
          <Animated.View accessibilityViewIsModal style={[styles.panneau, { maxHeight: height * 0.8 }, panneau]}>
            <View style={styles.titre}>
              <Texte taille={22} ligne={28} gras={700} serre={-0.4} accessibilityRole="header">
                {titre}
              </Texte>
              {detail ? (
                <Texte taille={15} ligne={21} couleur={couleurs.secondaire}>
                  {detail}
                </Texte>
              ) : null}
            </View>
            <ScrollView style={styles.defile} showsVerticalScrollIndicator={false}>
              {children}
            </ScrollView>
          </Animated.View>
        </GestureDetector>
      </GestureHandlerRootView>
    </Modal>
  );
}

const styles = StyleSheet.create({
  racine: { flex: 1, justifyContent: 'flex-end' },
  voile: { backgroundColor: 'rgba(0,0,0,.5)' },
  panneau: { marginBottom: 8, borderRadius: 54, paddingTop: 26, paddingHorizontal: 18, paddingBottom: 26, backgroundColor: couleurs.feuille, borderWidth: StyleSheet.hairlineWidth, borderColor: 'rgba(255,255,255,.2)', marginHorizontal: 8 },
  titre: { marginHorizontal: 14, marginBottom: 12, gap: 4 },
  defile: { flexGrow: 0 },
});
