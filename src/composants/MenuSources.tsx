import { useState } from 'react';
import { Pressable, StyleSheet } from 'react-native';
import { GENRES_SOURCE, TOUTES, useSources } from '@/etat/sources';
import { aller } from '@/ecrans/aller';
import { MARGE } from '@/theme';
import { Icone } from './Icone';
import { useMarges } from './marges';
import { Menu, type Choix } from './Menu';
import { Texte } from './Texte';

/** Nom de la source affichée ; se touche pour en changer. */
export function BoutonSource({ onOuvrir, ouvert }: { onOuvrir: () => void; ouvert: boolean }) {
  const nom = useSources((e) => (e.active === TOUTES ? 'Toutes' : e.sources.find((s) => s.id === e.active)?.nom)) ?? 'Séance';
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={`Source : ${nom}`} accessibilityState={{ expanded: ouvert }} onPress={onOuvrir} style={styles.bouton}>
      <Texte taille={24} ligne={30} gras={700} serre={-0.4} uneLigne style={styles.nom}>
        {nom}
      </Texte>
      <Icone nom="down" taille={18} trait={2.6} />
    </Pressable>
  );
}

export function MenuSources({ onFermer }: { onFermer: () => void }) {
  const { top } = useMarges();
  const { sources, active, choisir } = useSources();
  const [choix] = useState<Choix[]>(() => [
    ...sources.map((s) => ({ cle: s.id, nom: s.nom, detail: GENRES_SOURCE[s.acces.genre], actif: s.id === active, onPress: () => choisir(s.id) })),
    ...(sources.length > 1 ? [{ cle: TOUTES, nom: 'Toutes', detail: sources.length === 2 ? 'Les deux réunies' : `Les ${sources.length} réunies`, actif: active === TOUTES, onPress: () => choisir(TOUTES) }] : []),
  ]);
  return <Menu nom="Sources" choix={choix} actions={[{ cle: 'ajouter', nom: 'Ajouter une source', icone: 'plus', onPress: aller.ajouter }]} position={{ left: MARGE, top: top + 54, width: 284 }} onFermer={onFermer} />;
}

const styles = StyleSheet.create({
  bouton: { height: 46, flexDirection: 'row', alignItems: 'center', gap: 6, marginRight: 'auto', flexShrink: 1 },
  nom: { flexShrink: 1, textShadowColor: 'rgba(0,0,0,.35)', textShadowRadius: 12 },
});
