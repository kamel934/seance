import { StyleSheet, View } from 'react-native';
import { Attente } from '@/composants/Attente';
import { useMarges } from '@/composants/marges';
import { BoutonVerre } from '@/composants/Verre';
import { couleurs, MARGE } from '@/theme';
import { aller } from './aller';

/** Un titre gardé en favori ou en reprise peut disparaître de la liste du fournisseur. */
export function Introuvable({ titre, detail }: { titre: string; detail: string }) {
  const { top } = useMarges();
  return (
    <View style={styles.page}>
      <Attente titre={titre} detail={detail} />
      <View style={[styles.retour, { top }]}>
        <BoutonVerre icone="left" nom="Retour" trait={2.4} onPress={aller.retour} />
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  page: { flex: 1, backgroundColor: couleurs.fond },
  retour: { position: 'absolute', left: MARGE },
});
