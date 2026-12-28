import { StyleSheet, View } from 'react-native';
import { Appui } from '@/composants/Appui';
import { Texte } from '@/composants/Texte';
import type { Panne } from '@/domaine/lecture';
import { lecteur } from '@/etat/lecteur';
import { couleurs } from '@/theme';

/** La vidéo ne démarre pas : pourquoi, et quoi faire. */
export function PanneLecture({ panne, autre }: { panne: Panne; autre?: { nom: string; onPress: () => void } }) {
  return (
    <View pointerEvents="box-none" style={styles.centre} accessibilityLiveRegion="polite">
      <Texte taille={22} ligne={28} gras={600} centre>
        {panne.titre}
      </Texte>
      <Texte taille={16} ligne={23} couleur="rgba(255,255,255,.8)" centre style={styles.detail}>
        {panne.detail}
      </Texte>
      <View style={styles.boutons}>
        {!panne.definitive && (
          <Appui onPress={() => lecteur.reessayer()} style={styles.bouton}>
            <Texte gras={600} couleur={couleurs.encre}>
              Réessayer
            </Texte>
          </Appui>
        )}
        {autre && (
          <Appui onPress={autre.onPress} style={[styles.bouton, !panne.definitive && styles.second]}>
            <Texte gras={600} couleur={panne.definitive ? couleurs.encre : couleurs.blanc}>
              {autre.nom}
            </Texte>
          </Appui>
        )}
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  centre: { ...StyleSheet.absoluteFill, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 40 },
  detail: { marginTop: 8, maxWidth: 480 },
  boutons: { marginTop: 22, flexDirection: 'row', gap: 12 },
  bouton: { height: 50, borderRadius: 25, paddingHorizontal: 26, backgroundColor: couleurs.blanc, justifyContent: 'center' },
  second: { backgroundColor: 'rgba(255,255,255,.18)' },
});
