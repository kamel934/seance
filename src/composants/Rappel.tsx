import { Alert, Linking, Pressable, StyleSheet } from 'react-native';
import type { Chaine } from '@/domaine/catalogue';
import type { Programme } from '@/domaine/xtream';
import { usePreferences } from '@/etat/preferences';
import { basculerRappel, cleRappel } from '@/etat/rappels';
import { couleurs } from '@/theme';
import { Appui } from './Appui';
import { Icone } from './Icone';
import { Texte } from './Texte';

interface Props {
  chaine: Chaine;
  programme: Programme;
  /** Bouton avec son nom, plutôt qu’une simple cloche. */
  large?: boolean;
}

/** Prévient juste avant le début d’un programme. */
export function Rappel({ chaine, programme, large }: Props) {
  const mis = usePreferences((e) => cleRappel(chaine, programme) in e.rappels);
  const basculer = async () => {
    if (await basculerRappel(chaine, programme)) return;
    Alert.alert('Notifications coupées', 'Autorise les notifications de l’appli dans les réglages de l’iPhone pour recevoir ce rappel.', [
      { text: 'Annuler', style: 'cancel' },
      { text: 'Ouvrir les réglages', onPress: () => void Linking.openSettings() },
    ]);
  };
  const nom = `Me prévenir au début de ${programme.titre}`;
  if (!large)
    return (
      <Pressable accessibilityRole="button" accessibilityLabel={nom} accessibilityState={{ selected: mis }} onPress={() => void basculer()} style={styles.bouton}>
        <Icone nom={mis ? 'check' : 'bell'} taille={22} trait={mis ? 2.4 : 1.8} />
      </Pressable>
    );
  const couleur = mis ? couleurs.blanc : couleurs.fond;
  return (
    <Appui nom={nom} accessibilityState={{ selected: mis }} onPress={() => void basculer()} style={[styles.large, mis && styles.mis]}>
      <Icone nom={mis ? 'check' : 'bell'} taille={19} trait={mis ? 2.4 : 2} couleur={couleur} />
      <Texte taille={16} gras={600} couleur={couleur}>
        {mis ? 'Prévu' : 'Rappel'}
      </Texte>
    </Appui>
  );
}

const styles = StyleSheet.create({
  bouton: { width: 48, height: 48, alignItems: 'center', justifyContent: 'center' },
  large: { height: 44, marginRight: 8, borderRadius: 22, paddingLeft: 13, paddingRight: 16, flexDirection: 'row', alignItems: 'center', gap: 7, backgroundColor: couleurs.blanc },
  mis: { backgroundColor: 'rgba(255,255,255,.16)' },
});
