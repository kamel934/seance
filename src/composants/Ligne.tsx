import type { ReactNode } from 'react';
import { Pressable, StyleSheet, View } from 'react-native';
import { couleurs } from '@/theme';
import { Icone, type NomIcone } from './Icone';
import { Texte } from './Texte';

interface Props {
  nom: string;
  detail?: string;
  icone?: NomIcone;
  actif?: boolean;
  onPress?: () => void;
  /** Rien à toucher pour l’instant. */
  inactif?: boolean;
  droite?: ReactNode;
  /** Titre écrit au-dessus de la ligne, au début d’un groupe. */
  entete?: string;
}

/** Ligne d’une feuille : une version, une piste audio, une langue. */
export function Ligne({ nom, detail, icone, actif, onPress, inactif, droite, entete }: Props) {
  const ligne = (
    <Pressable accessibilityRole="button" accessibilityState={{ selected: !!actif, disabled: !!inactif }} disabled={inactif} onPress={onPress} style={({ pressed }) => [styles.ligne, detail ? styles.double : null, (actif || pressed) && styles.active, inactif && styles.eteinte]}>
      {icone && <Icone nom={icone} taille={22} />}
      <View style={styles.textes}>
        <Texte ligne={22} gras={600}>
          {nom}
        </Texte>
        {detail ? (
          <Texte taille={15} ligne={19} couleur={couleurs.secondaire}>
            {detail}
          </Texte>
        ) : null}
      </View>
      {droite ?? (actif ? <Icone nom="check" taille={21} trait={2.4} /> : null)}
    </Pressable>
  );
  if (!entete) return ligne;
  return (
    <>
      <Texte taille={18} ligne={24} gras={700} accessibilityRole="header" style={styles.entete}>
        {entete}
      </Texte>
      {ligne}
    </>
  );
}

const styles = StyleSheet.create({
  ligne: { minHeight: 52, paddingHorizontal: 14, borderRadius: 20, flexDirection: 'row', alignItems: 'center', gap: 12 },
  double: { minHeight: 62 },
  active: { backgroundColor: 'rgba(255,255,255,.12)' },
  eteinte: { opacity: 0.62 },
  textes: { flex: 1 },
  entete: { marginTop: 14, marginBottom: 4, marginHorizontal: 14 },
});
