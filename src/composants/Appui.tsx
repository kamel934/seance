import type { ReactNode } from 'react';
import { Pressable, type PressableProps, type StyleProp, type ViewStyle } from 'react-native';
import Animated, { useAnimatedStyle, useReducedMotion, useSharedValue, withSpring } from 'react-native-reanimated';

const PressableAnime = Animated.createAnimatedComponent(Pressable);
const RESSORT = { stiffness: 520, damping: 30, mass: 0.6 };

interface Props extends Omit<PressableProps, 'style' | 'children'> {
  /** Ce que lit VoiceOver. */
  nom?: string;
  style?: StyleProp<ViewStyle>;
  children?: ReactNode;
}

/** Zone à toucher qui s’enfonce légèrement sous le doigt. */
export function Appui({ nom, style, children, onPressIn, onPressOut, ...reste }: Props) {
  const calme = useReducedMotion();
  const echelle = useSharedValue(1);
  const anime = useAnimatedStyle(() => ({ transform: [{ scale: echelle.get() }] }));
  return (
    <PressableAnime
      accessibilityRole="button"
      accessibilityLabel={nom}
      {...reste}
      onPressIn={(e) => {
        if (!calme) echelle.set(withSpring(0.96, RESSORT));
        onPressIn?.(e);
      }}
      onPressOut={(e) => {
        echelle.set(withSpring(1, RESSORT));
        onPressOut?.(e);
      }}
      style={[style, anime]}>
      {children}
    </PressableAnime>
  );
}
