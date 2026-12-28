import { Text, type TextProps, type TextStyle } from 'react-native';
import { couleurs, polices } from '@/theme';

interface Props extends TextProps {
  taille?: number;
  /** Hauteur de ligne. */
  ligne?: number;
  gras?: keyof typeof polices;
  couleur?: string;
  centre?: boolean;
  serre?: number;
  /** Une seule ligne, coupée par des points de suspension. */
  uneLigne?: boolean;
}

export function Texte({ taille = 17, ligne = Math.round(taille * 1.3), gras = 400, couleur = couleurs.blanc, centre, serre, uneLigne, style, ...reste }: Props) {
  const base: TextStyle = { fontFamily: polices[gras], fontSize: taille, lineHeight: ligne, color: couleur, letterSpacing: serre, textAlign: centre ? 'center' : undefined };
  return <Text maxFontSizeMultiplier={1.2} numberOfLines={uneLigne ? 1 : undefined} {...reste} style={[base, style]} />;
}
