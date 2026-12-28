import { ScrollView, StyleSheet, View } from 'react-native';
import { useMarges } from '@/composants/marges';
import { Marque } from '@/composants/Marque';
import { Texte } from '@/composants/Texte';
import { FormulaireSource } from '@/ecrans/FormulaireSource';
import { couleurs, MARGE } from '@/theme';

/** Premier lancement : l’appli est vide tant qu’elle n’a pas de source. */
export default function Bienvenue() {
  const { top, bottom } = useMarges();
  return (
    <ScrollView style={styles.page} contentInsetAdjustmentBehavior="never" automaticallyAdjustKeyboardInsets keyboardShouldPersistTaps="handled" keyboardDismissMode="interactive" contentContainerStyle={{ paddingTop: top + 26, paddingBottom: bottom + 24, paddingHorizontal: MARGE }}>
      <View style={styles.tete}>
        <Marque taille={76} />
        <Texte taille={36} ligne={40} gras={700} serre={-1.1} accessibilityRole="header" style={styles.titre}>
          Séance
        </Texte>
        <Texte ligne={25} couleur="rgba(255,255,255,.8)" style={styles.texte}>
          Ajoute les codes ou le lien de ton fournisseur pour retrouver tes chaînes, tes films et tes séries.
        </Texte>
      </View>
      <FormulaireSource />
    </ScrollView>
  );
}

const styles = StyleSheet.create({
  page: { flex: 1, backgroundColor: couleurs.fond },
  tete: { marginBottom: 30 },
  titre: { marginTop: 22 },
  texte: { marginTop: 8 },
});
