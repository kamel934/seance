import { BlurView } from 'expo-blur';
import { GlassView, isLiquidGlassAvailable } from 'expo-glass-effect';
import type { ReactNode } from 'react';
import { StyleSheet, type StyleProp, View, type ViewStyle } from 'react-native';
import { couleurs } from '@/theme';
import { Appui } from './Appui';
import { Icone, type NomIcone } from './Icone';

const LIQUIDE = isLiquidGlassAvailable();

interface Props {
  style?: StyleProp<ViewStyle>;
  /** Le verre réagit sous le doigt. */
  interactif?: boolean;
  children?: ReactNode;
}

/** Le verre d’iOS 26 ; un flou sombre sur les systèmes plus anciens. */
export function Verre({ style, interactif, children }: Props) {
  if (LIQUIDE)
    return (
      <GlassView glassEffectStyle="regular" colorScheme="dark" isInteractive={interactif} style={style}>
        {children}
      </GlassView>
    );
  return (
    <View style={[style, styles.rogne]}>
      <BlurView intensity={42} tint="systemThinMaterialDark" style={StyleSheet.absoluteFill} />
      <View style={[StyleSheet.absoluteFill, styles.voile]} />
      {children}
    </View>
  );
}

interface PropsBouton {
  icone: NomIcone;
  nom: string;
  onPress?: () => void;
  taille?: number;
  tailleIcone?: number;
  trait?: number;
  plein?: boolean;
  couleur?: string;
  selectionne?: boolean;
  /** Blanc, avec l’icône foncée : ce que fait ce bouton est en cours. */
  actif?: boolean;
}

export function BoutonVerre({ icone, nom, onPress, taille = 46, tailleIcone = 22, trait, plein, couleur, selectionne, actif }: PropsBouton) {
  const rond = { width: taille, height: taille, borderRadius: taille / 2 };
  return (
    <Appui nom={nom} onPress={onPress} hitSlop={4} accessibilityState={selectionne === undefined ? undefined : { selected: selectionne }} style={rond}>
      {actif ? (
        <View style={[rond, styles.centre, styles.actif]}>
          <Icone nom={icone} taille={tailleIcone} trait={trait} plein={plein} couleur={couleurs.fond} />
        </View>
      ) : (
        <Verre interactif style={[rond, styles.centre]}>
          <Icone nom={icone} taille={tailleIcone} trait={trait} plein={plein} couleur={couleur} />
        </Verre>
      )}
    </Appui>
  );
}

const styles = StyleSheet.create({
  rogne: { overflow: 'hidden' },
  voile: { backgroundColor: 'rgba(44,46,54,.34)', borderRadius: 999, borderWidth: StyleSheet.hairlineWidth, borderColor: 'rgba(255,255,255,.22)' },
  centre: { alignItems: 'center', justifyContent: 'center' },
  actif: { backgroundColor: couleurs.blanc },
});
