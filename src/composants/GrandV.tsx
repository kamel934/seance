import { useEffect } from 'react';
import { StyleSheet, View } from 'react-native';
import Animated, { useAnimatedStyle, useReducedMotion, useSharedValue, withDelay, withSpring } from 'react-native-reanimated';
import Svg, { Defs, LinearGradient, Path, Stop } from 'react-native-svg';

const ELAN = { stiffness: 90, damping: 15, mass: 1 };

/** Le V du logo, sans son cadre : ses deux pans de satin se rejoignent à l’arrivée. */
export function GrandV({ taille }: { taille: number }) {
  const calme = useReducedMotion();
  const gauche = useSharedValue(calme ? 1 : 0);
  const droite = useSharedValue(calme ? 1 : 0);
  useEffect(() => {
    gauche.set(withDelay(250, withSpring(1, ELAN)));
    droite.set(withDelay(430, withSpring(1, ELAN)));
  }, [gauche, droite]);
  const styleGauche = useAnimatedStyle(() => ({ opacity: Math.min(1, Math.max(0, gauche.get() * 1.6)), transform: [{ translateX: (gauche.get() - 1) * taille * 0.42 }, { translateY: (gauche.get() - 1) * taille * 0.95 }] }));
  const styleDroite = useAnimatedStyle(() => ({ opacity: Math.min(1, Math.max(0, droite.get() * 1.6)), transform: [{ translateX: (1 - droite.get()) * taille * 0.42 }, { translateY: (droite.get() - 1) * taille * 0.95 }] }));
  return (
    <View style={{ width: taille, height: taille * 0.88 }} accessible={false}>
      <Animated.View style={[StyleSheet.absoluteFill, styleGauche]}>
        <Svg width="100%" height="100%" viewBox="170 214 684 598">
          <Defs>
            <LinearGradient id="pan1" gradientUnits="userSpaceOnUse" x1="230" y1="220" x2="540" y2="810">
              <Stop offset="0" stopColor="#ff9aa8" />
              <Stop offset="0.35" stopColor="#f0476b" />
              <Stop offset="1" stopColor="#7d0b34" />
            </LinearGradient>
          </Defs>
          <Path d="M192 236H362L586 790H438Z" fill="url(#pan1)" stroke="url(#pan1)" strokeWidth={36} strokeLinejoin="round" />
        </Svg>
      </Animated.View>
      <Animated.View style={[StyleSheet.absoluteFill, styleDroite]}>
        <Svg width="100%" height="100%" viewBox="170 214 684 598">
          <Defs>
            <LinearGradient id="pan2" gradientUnits="userSpaceOnUse" x1="820" y1="210" x2="470" y2="810">
              <Stop offset="0" stopColor="#ffe3d6" />
              <Stop offset="0.4" stopColor="#ff7f8b" />
              <Stop offset="1" stopColor="#d31f55" />
            </LinearGradient>
          </Defs>
          <Path d="M662 236H832L586 790H438Z" fill="url(#pan2)" stroke="url(#pan2)" strokeWidth={36} strokeLinejoin="round" />
        </Svg>
      </Animated.View>
    </View>
  );
}
