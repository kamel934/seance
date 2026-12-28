import { useState, type ReactNode } from 'react';
import { StyleSheet, View, type StyleProp, type ViewStyle } from 'react-native';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import Animated, { runOnJS, useAnimatedStyle, useSharedValue, withTiming } from 'react-native-reanimated';

interface Props {
  /** De 0 à 1. */
  valeur: number;
  /** Part déjà téléchargée, de 0 à 1. */
  charge?: number;
  /** Ce que lit VoiceOver. */
  nom: string;
  lu: string;
  /** Part ajoutée ou retirée par un geste de VoiceOver. */
  pas?: number;
  /** Pendant le glissement ; `undefined` quand le doigt se lève. */
  onGlisse?: (valeur: number | undefined) => void;
  onChoix: (valeur: number) => void;
  style?: StyleProp<ViewStyle>;
  /** Dessiné au-dessus du doigt pendant le glissement. */
  bulle?: (valeur: number, x: number, largeur: number) => ReactNode;
}

/** Barre que l’on fait glisser : position dans un film, volume. Elle grossit sous le doigt. */
export function Curseur({ valeur, charge = 0, nom, lu, pas = 0.02, onGlisse, onChoix, style, bulle }: Props) {
  const [largeur, setLargeur] = useState(0);
  const [tient, setTient] = useState<number>();
  const epaisseur = useSharedValue(6);
  const ici = tient ?? valeur;

  const suivre = (x: number, fini: boolean) => {
    const v = Math.min(1, Math.max(0, x / (largeur || 1)));
    setTient(fini ? undefined : v);
    onGlisse?.(fini ? undefined : v);
    if (fini) onChoix(v);
  };
  const lacher = () => {
    setTient(undefined);
    onGlisse?.(undefined);
  };
  const geste = Gesture.Pan()
    .minDistance(0)
    .hitSlop({ vertical: 6 })
    .onBegin((e) => {
      epaisseur.set(withTiming(10, { duration: 120 }));
      runOnJS(suivre)(e.x, false);
    })
    .onUpdate((e) => runOnJS(suivre)(e.x, false))
    .onEnd((e) => runOnJS(suivre)(e.x, true))
    .onFinalize((_e, reussi) => {
      epaisseur.set(withTiming(6, { duration: 160 }));
      if (!reussi) runOnJS(lacher)();
    });
  const barre = useAnimatedStyle(() => ({ height: epaisseur.get(), borderRadius: epaisseur.get() / 2 }));

  return (
    <GestureDetector gesture={geste}>
      <View
        accessible
        accessibilityRole="adjustable"
        accessibilityLabel={nom}
        accessibilityValue={{ text: lu }}
        accessibilityActions={[{ name: 'increment' }, { name: 'decrement' }]}
        onAccessibilityAction={(e) => onChoix(Math.min(1, Math.max(0, valeur + (e.nativeEvent.actionName === 'increment' ? pas : -pas))))}
        onLayout={(e) => setLargeur(e.nativeEvent.layout.width)}
        style={[styles.zone, style]}>
        <Animated.View style={[styles.barre, barre]}>
          {charge > ici && <View style={[styles.part, styles.charge, { width: `${Math.min(1, charge) * 100}%` }]} />}
          <View style={[styles.part, styles.faite, { width: `${ici * 100}%` }]} />
        </Animated.View>
        {tient !== undefined && bulle?.(tient, tient * largeur, largeur)}
      </View>
    </GestureDetector>
  );
}

const styles = StyleSheet.create({
  zone: { height: 44, justifyContent: 'center' },
  barre: { overflow: 'hidden', backgroundColor: 'rgba(255,255,255,.32)' },
  part: { position: 'absolute', left: 0, top: 0, bottom: 0 },
  charge: { backgroundColor: 'rgba(255,255,255,.3)' },
  faite: { backgroundColor: '#fff' },
});
