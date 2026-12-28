import { useRef, useState, type ReactNode, type Ref } from 'react';
import { Pressable, StyleSheet, TextInput, View, type TextInputInstance, type TextInputProps } from 'react-native';
import { couleurs, polices } from '@/theme';
import { Icone } from './Icone';
import { Texte } from './Texte';

interface PropsChamp extends TextInputProps {
  nom: string;
  /** Premier et dernier champ d’un groupe : coins arrondis. */
  premier?: boolean;
  dernier?: boolean;
  droite?: ReactNode;
}

/** Ligne d’un formulaire : libellé à gauche, saisie à droite. */
export function Champ({ nom, premier, dernier, droite, style, ...reste }: PropsChamp) {
  const [actif, setActif] = useState(false);
  const saisie = useRef<TextInputInstance>(null);
  return (
    <Pressable accessible={false} onPress={() => saisie.current?.focus()} style={[styles.champ, premier && styles.premier, dernier && styles.dernier, !premier && styles.filet, actif && styles.actif]}>
      <Texte couleur="rgba(255,255,255,.76)" style={styles.nom}>
        {nom}
      </Texte>
      <TextInput
        ref={saisie}
        accessibilityLabel={nom}
        placeholderTextColor="rgba(255,255,255,.55)"
        selectionColor={couleurs.blanc}
        keyboardAppearance="dark"
        autoCapitalize="none"
        autoCorrect={false}
        spellCheck={false}
        maxFontSizeMultiplier={1.2}
        {...reste}
        onFocus={() => setActif(true)}
        onBlur={() => setActif(false)}
        style={[styles.saisie, style]}
      />
      {droite}
    </Pressable>
  );
}

interface PropsRecherche extends TextInputProps {
  valeur: string;
  onChanger: (texte: string) => void;
  hauteur?: number;
  ref?: Ref<TextInputInstance>;
}

/** Champ de recherche arrondi, avec sa croix pour effacer. */
export function ChampRecherche({ valeur, onChanger, hauteur = 48, ref, ...reste }: PropsRecherche) {
  const [actif, setActif] = useState(false);
  return (
    <View style={[styles.recherche, { height: hauteur, borderRadius: hauteur / 2 }, actif && styles.actif]}>
      <Icone nom="search" taille={21} trait={2.2} />
      <TextInput
        ref={ref}
        value={valeur}
        onChangeText={onChanger}
        placeholderTextColor={couleurs.discret}
        selectionColor={couleurs.blanc}
        keyboardAppearance="dark"
        returnKeyType="search"
        autoCapitalize="none"
        autoCorrect={false}
        spellCheck={false}
        maxFontSizeMultiplier={1.2}
        {...reste}
        onFocus={() => setActif(true)}
        onBlur={() => setActif(false)}
        style={[styles.saisie, styles.saisieRecherche]}
      />
      {valeur ? (
        <Pressable accessibilityRole="button" accessibilityLabel="Effacer" onPress={() => onChanger('')} style={styles.effacer}>
          <View style={styles.croix}>
            <Icone nom="close" taille={14} trait={3} couleur={couleurs.fond} />
          </View>
        </Pressable>
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  champ: { minHeight: 56, paddingLeft: 16, paddingRight: 6, flexDirection: 'row', alignItems: 'center', gap: 12, borderWidth: 2, borderColor: 'transparent' },
  premier: { borderTopLeftRadius: 22, borderTopRightRadius: 22 },
  dernier: { borderBottomLeftRadius: 22, borderBottomRightRadius: 22 },
  filet: { borderTopWidth: 1, borderTopColor: couleurs.filet },
  actif: { borderWidth: 2, borderColor: couleurs.blanc, borderTopColor: couleurs.blanc },
  nom: { width: 108, flexShrink: 0 },
  saisie: { flex: 1, minWidth: 0, alignSelf: 'stretch', color: couleurs.blanc, fontFamily: polices[400], fontSize: 17, paddingVertical: 0, outlineStyle: 'none' as 'solid' },
  recherche: { flexDirection: 'row', alignItems: 'center', gap: 10, paddingLeft: 14, paddingRight: 2, backgroundColor: couleurs.surface, borderWidth: 2, borderColor: 'transparent' },
  saisieRecherche: { fontFamily: polices[500], fontSize: 18 },
  effacer: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center' },
  croix: { width: 22, height: 22, borderRadius: 11, backgroundColor: 'rgba(255,255,255,.72)', alignItems: 'center', justifyContent: 'center' },
});
