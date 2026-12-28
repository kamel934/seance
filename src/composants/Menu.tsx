import { BlurView } from 'expo-blur';
import { Pressable, StyleSheet, View, type ViewStyle } from 'react-native';
import Animated, { FadeIn, FadeOut } from 'react-native-reanimated';
import { Icone, type NomIcone } from './Icone';
import { Texte } from './Texte';

export interface Choix {
  cle: string;
  nom: string;
  detail?: string;
  icone?: NomIcone;
  actif?: boolean;
  onPress: () => void;
}

interface Props {
  nom: string;
  choix: Choix[];
  /** Actions séparées des choix par un filet. */
  actions?: Choix[];
  position: Pick<ViewStyle, 'left' | 'right' | 'top' | 'bottom' | 'width'>;
  onFermer: () => void;
}

/** Petit menu flottant, fermé en touchant à côté. */
export function Menu({ nom, choix, actions = [], position, onFermer }: Props) {
  const ligne = (c: Choix) => (
    <Pressable
      key={c.cle}
      accessibilityRole="menuitem"
      accessibilityState={{ selected: !!c.actif }}
      onPress={() => {
        onFermer();
        c.onPress();
      }}
      style={({ pressed }) => [styles.choix, c.detail ? styles.double : null, pressed && styles.presse]}>
      {c.icone && <Icone nom={c.icone} taille={20} trait={2} />}
      <View style={styles.textes}>
        <Texte gras={500} ligne={21} uneLigne>
          {c.nom}
        </Texte>
        {c.detail ? (
          <Texte taille={14} ligne={18} couleur="rgba(255,255,255,.7)" uneLigne>
            {c.detail}
          </Texte>
        ) : null}
      </View>
      {c.actif && <Icone nom="check" taille={20} trait={2.4} />}
    </Pressable>
  );
  return (
    <View style={[StyleSheet.absoluteFill, styles.dessus]}>
      <Pressable accessibilityLabel="Fermer le menu" onPress={onFermer} style={StyleSheet.absoluteFill} />
      <Animated.View entering={FadeIn.duration(130)} exiting={FadeOut.duration(110)} accessibilityRole="menu" accessibilityLabel={nom} style={[styles.menu, position]}>
        <BlurView intensity={70} tint="systemThickMaterialDark" style={StyleSheet.absoluteFill} />
        <View style={[StyleSheet.absoluteFill, styles.voile]} />
        {choix.map(ligne)}
        {actions.length > 0 && choix.length > 0 && <View style={styles.filet} />}
        {actions.map(ligne)}
      </Animated.View>
    </View>
  );
}

const styles = StyleSheet.create({
  dessus: { zIndex: 20 },
  menu: { position: 'absolute', borderRadius: 22, padding: 6, overflow: 'hidden', borderWidth: StyleSheet.hairlineWidth, borderColor: 'rgba(255,255,255,.2)' },
  voile: { backgroundColor: 'rgba(38,40,47,.72)' },
  choix: { minHeight: 48, paddingHorizontal: 12, borderRadius: 16, flexDirection: 'row', alignItems: 'center', gap: 12 },
  double: { minHeight: 56 },
  presse: { backgroundColor: 'rgba(255,255,255,.12)' },
  textes: { flex: 1 },
  filet: { height: 1, marginVertical: 5, marginHorizontal: 12, backgroundColor: 'rgba(255,255,255,.14)' },
});
