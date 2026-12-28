import { TabList, Tabs, TabSlot, TabTrigger, type TabTriggerSlotProps } from 'expo-router/ui';
import type { Ref } from 'react';
import { Pressable, StyleSheet, View, type HostInstance } from 'react-native';
import { Icone, type NomIcone } from '@/composants/Icone';
import { MiniTele } from '@/composants/MiniTele';
import { useTelevise } from '@/etat/tele';
import { Texte } from '@/composants/Texte';
import { Verre } from '@/composants/Verre';
import { couleurs } from '@/theme';

const ONGLETS = [
  { name: 'index', href: '/', icone: 'home', nom: 'Accueil' },
  { name: 'direct', href: '/direct', icone: 'tv', nom: 'Direct' },
  { name: 'films', href: '/films', icone: 'film', nom: 'Films' },
  { name: 'series', href: '/series', icone: 'serie', nom: 'Séries' },
] as const;

/** Aperçu dans un navigateur : la barre d’onglets dessinée dans la maquette. */
export default function Onglets() {
  const televise = useTelevise();
  return (
    <Tabs style={styles.racine}>
      <TabSlot style={styles.racine} />
      {televise && (
        <Verre style={styles.tele}>
          <MiniTele />
        </Verre>
      )}
      <TabList style={styles.barre}>
        <Verre style={styles.fond} />
        {ONGLETS.map((o) => (
          <TabTrigger key={o.name} name={o.name} href={o.href} asChild>
            <Onglet icone={o.icone} nom={o.nom} />
          </TabTrigger>
        ))}
        <TabTrigger name="recherche" href="/recherche" asChild>
          <Onglet icone="search" nom="Rechercher" rond />
        </TabTrigger>
      </TabList>
    </Tabs>
  );
}

function Onglet({ icone, nom, rond, isFocused, ref, ...reste }: TabTriggerSlotProps & { icone: NomIcone; nom: string; rond?: boolean; ref?: Ref<HostInstance> }) {
  return (
    <Pressable ref={ref} {...reste} accessibilityLabel={nom} style={rond ? styles.rond : styles.onglet}>
      {rond ? (
        <Verre style={styles.verreRond}>
          <Icone nom={icone} taille={25} />
        </Verre>
      ) : (
        <View style={[styles.contenu, isFocused && styles.actif]}>
          <Icone nom={icone} taille={23} />
          <Texte taille={13} ligne={15} gras={isFocused ? 600 : 500}>
            {nom}
          </Texte>
        </View>
      )}
    </Pressable>
  );
}

const styles = StyleSheet.create({
  racine: { flex: 1, backgroundColor: couleurs.fond },
  barre: { position: 'absolute', left: 20, right: 20, bottom: 24, height: 62, flexDirection: 'row', justifyContent: 'flex-start' },
  tele: { position: 'absolute', left: 20, right: 20, bottom: 96, height: 54, borderRadius: 27 },
  fond: { position: 'absolute', left: 0, right: 72, top: 0, bottom: 0, borderRadius: 31 },
  onglet: { flex: 1 },
  rond: { width: 62, marginLeft: 10 },
  contenu: { height: 54, margin: 4, borderRadius: 27, alignItems: 'center', justifyContent: 'center', gap: 2 },
  actif: { backgroundColor: 'rgba(255,255,255,.2)' },
  verreRond: { width: 62, height: 62, borderRadius: 31, alignItems: 'center', justifyContent: 'center' },
});
