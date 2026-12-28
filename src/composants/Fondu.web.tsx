import type { ReactNode } from 'react';
import { View, type StyleProp, type ViewStyle } from 'react-native';

interface Props {
  de: number;
  a: number;
  versDroite?: boolean;
  style?: StyleProp<ViewStyle>;
  children: ReactNode;
}

export function Fondu({ de, a, versDroite, style, children }: Props) {
  const masque = `linear-gradient(${versDroite ? 'to right' : 'to bottom'}, #000 ${de * 100}%, transparent ${a * 100}%)`;
  return (
    <View pointerEvents={versDroite ? 'auto' : 'none'} style={[style, { maskImage: masque, overflow: 'hidden' } as ViewStyle]}>
      {children}
    </View>
  );
}
