import { Pressable, ScrollView, StyleSheet, View } from 'react-native';
import { couleurs, MARGE } from '@/theme';
import { Icone, type NomIcone } from './Icone';
import { Texte } from './Texte';

export interface Puce {
  cle: string;
  nom: string;
  /** Écrit après le nom, plus discret. */
  nombre?: string;
  icone?: NomIcone;
  active?: boolean;
  onPress: () => void;
}

/** Filtres à toucher, sur une ligne qui défile. */
export function Puces({ puces, marge = MARGE }: { puces: Puce[]; marge?: number }) {
  return (
    <ScrollView horizontal showsHorizontalScrollIndicator={false} keyboardShouldPersistTaps="handled" style={styles.ligne} contentContainerStyle={[styles.contenu, { paddingHorizontal: marge }]}>
      {puces.map((p) => (
        <Pressable key={p.cle} accessibilityRole="button" accessibilityState={{ selected: !!p.active }} onPress={p.onPress} style={styles.zone}>
          <View style={[styles.puce, p.icone && styles.avecIcone, p.active && styles.active]}>
            {p.icone && <Icone nom={p.icone} taille={19} trait={2} couleur={p.active ? couleurs.fond : couleurs.blanc} />}
            <Texte taille={16} gras={500} couleur={p.active ? couleurs.fond : couleurs.blanc} maxFontSizeMultiplier={1.1}>
              {p.nom}
            </Texte>
            {p.nombre ? (
              <Texte taille={16} gras={500} couleur={p.active ? 'rgba(20,22,27,.7)' : 'rgba(255,255,255,.7)'} maxFontSizeMultiplier={1.1}>
                {p.nombre}
              </Texte>
            ) : null}
          </View>
        </Pressable>
      ))}
    </ScrollView>
  );
}

const styles = StyleSheet.create({
  ligne: { height: 44, flexGrow: 0 },
  contenu: { gap: 8 },
  zone: { height: 44, justifyContent: 'center' },
  puce: { height: 36, borderRadius: 18, paddingHorizontal: 15, flexDirection: 'row', alignItems: 'center', gap: 7, backgroundColor: couleurs.surface },
  avecIcone: { paddingLeft: 11, paddingRight: 14 },
  active: { backgroundColor: couleurs.blanc },
});
