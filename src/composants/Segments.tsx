import { Pressable, StyleSheet, View } from 'react-native';
import { couleurs } from '@/theme';
import { Texte } from './Texte';

interface Props<T extends string> {
  choix: { cle: T; nom: string }[];
  actif: T;
  onChoisir: (cle: T) => void;
}

/** Deux ou trois choix côte à côte, dont un seul est actif. */
export function Segments<T extends string>({ choix, actif, onChoisir }: Props<T>) {
  return (
    <View accessibilityRole="tablist" style={styles.fond}>
      {choix.map((c) => (
        <Pressable key={c.cle} accessibilityRole="tab" accessibilityState={{ selected: c.cle === actif }} onPress={() => onChoisir(c.cle)} style={[styles.choix, c.cle === actif && styles.actif]}>
          <Texte taille={16} gras={600} couleur={c.cle === actif ? couleurs.fond : couleurs.blanc} maxFontSizeMultiplier={1.1}>
            {c.nom}
          </Texte>
        </Pressable>
      ))}
    </View>
  );
}

const styles = StyleSheet.create({
  fond: { height: 46, borderRadius: 23, padding: 3, flexDirection: 'row', backgroundColor: 'rgba(255,255,255,.12)' },
  choix: { flex: 1, borderRadius: 20, alignItems: 'center', justifyContent: 'center' },
  actif: { backgroundColor: couleurs.blanc },
});
