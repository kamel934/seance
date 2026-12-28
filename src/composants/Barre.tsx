import { StyleSheet, View, type StyleProp, type ViewStyle } from 'react-native';

/** Trait d’avancement : film en cours, programme en direct. */
export function Barre({ part, fond, couleur, style }: { part: number; fond?: string; couleur?: string; style?: StyleProp<ViewStyle> }) {
  return (
    <View style={[styles.fond, fond ? { backgroundColor: fond } : undefined, style]}>
      <View style={[styles.plein, couleur ? { backgroundColor: couleur } : undefined, { width: `${Math.round(Math.min(1, Math.max(0, part)) * 100)}%` }]} />
    </View>
  );
}

const styles = StyleSheet.create({
  fond: { height: 4, borderRadius: 2, backgroundColor: 'rgba(255,255,255,.34)', overflow: 'hidden' },
  plein: { height: 4, borderRadius: 2, backgroundColor: '#fff' },
});
