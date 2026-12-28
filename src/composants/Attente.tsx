import type { ReactNode } from 'react';
import { ActivityIndicator, StyleSheet, View } from 'react-native';
import { couleurs } from '@/theme';
import { Appui } from './Appui';
import { Texte } from './Texte';

interface Props {
  titre: string;
  detail?: string;
  tourne?: boolean;
  action?: { nom: string; onPress: () => void };
  children?: ReactNode;
}

/** Au milieu d’un écran sans contenu : ce qui se passe, et quoi faire. */
export function Attente({ titre, detail, tourne, action, children }: Props) {
  return (
    <View style={styles.centre} accessibilityLiveRegion="polite">
      {tourne && <ActivityIndicator color={couleurs.blanc} size="large" style={styles.roue} />}
      <Texte taille={22} ligne={28} gras={600} centre>
        {titre}
      </Texte>
      {detail ? (
        <Texte taille={16} ligne={23} couleur={couleurs.secondaire} centre style={styles.detail}>
          {detail}
        </Texte>
      ) : null}
      {action && (
        <Appui onPress={action.onPress} style={styles.bouton}>
          <Texte taille={17} gras={600} couleur={couleurs.encre}>
            {action.nom}
          </Texte>
        </Appui>
      )}
      {children}
    </View>
  );
}

const styles = StyleSheet.create({
  centre: { flex: 1, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 44 },
  roue: { marginBottom: 20 },
  detail: { marginTop: 8 },
  bouton: { marginTop: 22, height: 50, borderRadius: 25, paddingHorizontal: 26, backgroundColor: couleurs.blanc, alignItems: 'center', justifyContent: 'center' },
});
