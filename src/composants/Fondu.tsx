import MaskedView from '@react-native-masked-view/masked-view';
import { LinearGradient } from 'expo-linear-gradient';
import type { ComponentType, ReactElement, ReactNode } from 'react';
import { StyleSheet, type StyleProp, type ViewStyle } from 'react-native';

// Les types de cette bibliothèque datent d’un React plus ancien.
const Masque = MaskedView as unknown as ComponentType<{ maskElement: ReactElement; style?: StyleProp<ViewStyle>; pointerEvents?: 'none'; children: ReactNode }>;

interface Props {
  /** Part de la hauteur (ou de la largeur), de 0 à 1, entre lesquelles le contenu disparaît. */
  de: number;
  a: number;
  /** Fond vers la droite une ligne qui défile et se touche ; sinon, une image se fond vers le bas. */
  versDroite?: boolean;
  style?: StyleProp<ViewStyle>;
  children: ReactNode;
}

/** Contenu qui se fond dans l’arrière-plan. */
export function Fondu({ de, a, versDroite, style, children }: Props) {
  const fin = versDroite ? { x: 1, y: 0 } : { x: 0, y: 1 };
  return (
    <Masque style={style} pointerEvents={versDroite ? undefined : 'none'} maskElement={<LinearGradient colors={['#000', '#000', 'transparent']} locations={[0, de, a]} start={{ x: 0, y: 0 }} end={fin} style={StyleSheet.absoluteFill} />}>
      {children}
    </Masque>
  );
}
