import type { ReactElement } from 'react';
import { FlatList, Pressable, StyleSheet, View } from 'react-native';
import { MARGE } from '@/theme';
import { Icone } from './Icone';
import { Texte } from './Texte';

interface Props<T> {
  titre: string;
  /** Ouvre la liste complète. */
  onTitre?: () => void;
  donnees: T[];
  cle: (x: T) => string;
  rendre: (x: T) => ReactElement;
  /** Ajouté au bout de la rangée. */
  fin?: ReactElement;
  haut?: number;
}

/** Titre et cartes qui défilent de gauche à droite. */
export function Rangee<T>({ titre, onTitre, donnees, cle, rendre, fin, haut = 28 }: Props<T>) {
  if (!donnees.length) return null;
  return (
    <View style={{ paddingTop: haut }}>
      <Titre titre={titre} onPress={onTitre} />
      <FlatList
        horizontal
        data={donnees}
        keyExtractor={cle}
        renderItem={({ item }) => rendre(item)}
        ItemSeparatorComponent={Ecart}
        ListFooterComponent={fin}
        ListFooterComponentStyle={fin ? styles.fin : undefined}
        showsHorizontalScrollIndicator={false}
        contentContainerStyle={styles.contenu}
        initialNumToRender={4}
        windowSize={5}
      />
    </View>
  );
}

const Ecart = () => <View style={styles.ecart} />;

export function Titre({ titre, onPress }: { titre: string; onPress?: () => void }) {
  const texte = (
    <Texte taille={20} ligne={24} gras={600} serre={-0.2} accessibilityRole="header">
      {titre}
    </Texte>
  );
  if (!onPress) return <View style={styles.titre}>{texte}</View>;
  return (
    <Pressable accessibilityRole="button" accessibilityHint="Ouvre la liste complète" onPress={onPress} style={styles.lien}>
      {texte}
      <Icone nom="right" taille={18} trait={2.4} />
    </Pressable>
  );
}

const styles = StyleSheet.create({
  titre: { marginHorizontal: MARGE, marginBottom: 12 },
  lien: { marginHorizontal: MARGE, marginTop: -10, marginBottom: 2, height: 44, flexDirection: 'row', alignItems: 'center', gap: 3, alignSelf: 'flex-start' },
  contenu: { paddingHorizontal: MARGE },
  ecart: { width: 12 },
  fin: { paddingLeft: 12 },
});
