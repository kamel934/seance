import { BlurView } from 'expo-blur';
import type { ReactNode } from 'react';
import { Pressable, ScrollView, StyleSheet, useWindowDimensions, View } from 'react-native';
import Animated, { Easing, FadeIn, FadeOut, SlideInRight, SlideOutRight } from 'react-native-reanimated';

/** Panneau qui glisse depuis la droite de la vidéo ; se ferme en touchant à côté. */
export function Panneau({ nom, onFermer, children }: { nom: string; onFermer: () => void; children: ReactNode }) {
  const { width } = useWindowDimensions();
  return (
    <View style={StyleSheet.absoluteFill}>
      <Animated.View entering={FadeIn.duration(160)} exiting={FadeOut.duration(140)} style={[StyleSheet.absoluteFill, styles.voile]}>
        <Pressable accessibilityLabel="Fermer le panneau" onPress={onFermer} style={StyleSheet.absoluteFill} />
      </Animated.View>
      <Animated.View entering={SlideInRight.duration(280).easing(Easing.bezier(0.2, 0.85, 0.25, 1).factory())} exiting={SlideOutRight.duration(180)} accessibilityViewIsModal accessibilityLabel={nom} style={[styles.panneau, { width: Math.min(372, width - 28) }]}>
        <BlurView intensity={80} tint="systemThickMaterialDark" style={StyleSheet.absoluteFill} />
        <View style={[StyleSheet.absoluteFill, styles.teinte]} />
        <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={styles.contenu}>
          {children}
        </ScrollView>
      </Animated.View>
    </View>
  );
}

const styles = StyleSheet.create({
  voile: { backgroundColor: 'rgba(0,0,0,.28)' },
  panneau: { position: 'absolute', right: 14, top: 14, bottom: 14, borderRadius: 48, overflow: 'hidden', borderWidth: StyleSheet.hairlineWidth, borderColor: 'rgba(255,255,255,.22)' },
  teinte: { backgroundColor: 'rgba(36,38,45,.62)' },
  contenu: { paddingVertical: 22, paddingHorizontal: 16 },
});
