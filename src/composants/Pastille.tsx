import { StyleSheet, View } from 'react-native';
import { couleurs } from '@/theme';
import { Texte } from './Texte';

/** Pastille claire posée sur une image : « Nouveau », « S2 É5 ». */
export function Pastille({ nom }: { nom: string }) {
  return (
    <View style={styles.pastille}>
      <Texte taille={13} ligne={17} gras={700} couleur={couleurs.encre} maxFontSizeMultiplier={1}>
        {nom}
      </Texte>
    </View>
  );
}

const styles = StyleSheet.create({
  pastille: { alignSelf: 'flex-start', borderRadius: 7, paddingHorizontal: 7, paddingVertical: 3, backgroundColor: couleurs.blanc },
});
