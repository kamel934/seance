import Svg, { Defs, LinearGradient, Path, Rect, Stop } from 'react-native-svg';

/** Le pictogramme de l’appli : un écran allumé dans une salle sombre. */
export function Marque({ taille = 64 }: { taille?: number }) {
  return (
    <Svg width={taille} height={taille} viewBox="0 0 100 100">
      <Defs>
        <LinearGradient id="salle" x1="0" y1="0" x2="0" y2="1">
          <Stop offset="0" stopColor="#2c3a5e" />
          <Stop offset="1" stopColor="#10141f" />
        </LinearGradient>
        <LinearGradient id="lueur" x1="0" y1="0" x2="0" y2="1">
          <Stop offset="0" stopColor="#ffe3a8" stopOpacity="0.62" />
          <Stop offset="1" stopColor="#ffe3a8" stopOpacity="0" />
        </LinearGradient>
        <LinearGradient id="ecran" x1="0" y1="0" x2="1" y2="1">
          <Stop offset="0" stopColor="#fff" />
          <Stop offset="1" stopColor="#ffe7b8" />
        </LinearGradient>
      </Defs>
      <Rect width="100" height="100" rx="23" fill="url(#salle)" />
      <Path d="M20 60h60l14 40H6z" fill="url(#lueur)" />
      <Rect x="18" y="24" width="64" height="38" rx="6" fill="url(#ecran)" />
      <Path d="M44.6 34.4v17.2a1.5 1.5 0 0 0 2.3 1.3l13.4-8.6a1.5 1.5 0 0 0 0-2.6l-13.4-8.6a1.5 1.5 0 0 0-2.3 1.3z" fill="#141a2b" />
    </Svg>
  );
}
