import { Pressable, ScrollView, StyleSheet, View } from 'react-native';
import Animated, { LinearTransition } from 'react-native-reanimated';
import { Attente } from '@/composants/Attente';
import { Logo } from '@/composants/Cartes';
import { Icone, type NomIcone } from '@/composants/Icone';
import { useMarges } from '@/composants/marges';
import { Texte } from '@/composants/Texte';
import { BoutonVerre } from '@/composants/Verre';
import { chainesDuGroupe } from '@/domaine/direct';
import { aller } from '@/ecrans/aller';
import { useCatalogue } from '@/etat/catalogue';
import { basculerFavorite } from '@/etat/favoris';
import { usePreferences } from '@/etat/preferences';
import { couleurs, MARGE } from '@/theme';

/** L’ordre des chaînes favorites : celui de l’accueil, du guide et du zapping. */
export default function Favoris() {
  const { top, bottom } = useMarges();
  const { chaines } = useCatalogue();
  const favorites = usePreferences((e) => e.chainesFavorites);
  const echanger = usePreferences((e) => e.echangerFavorites);
  const liste = chainesDuGroupe(chaines, 'favoris', favorites);
  return (
    <View style={styles.page}>
      {liste.length ? (
        <ScrollView contentInsetAdjustmentBehavior="never" contentContainerStyle={{ paddingTop: top + 64, paddingBottom: bottom + 24 }} scrollIndicatorInsets={{ top: 64 }}>
          {liste.map((c, i) => {
            const [avant, apres] = [liste[i - 1], liste[i + 1]];
            return (
              <Animated.View key={c.id} layout={LinearTransition.duration(180)} style={styles.rang}>
                <View style={styles.logo}>
                  <Logo chaine={c} largeur={62} hauteur={36} taille={13} />
                </View>
                <Texte gras={600} uneLigne style={styles.nom}>
                  {c.nom}
                </Texte>
                <Bouton icone="up" nom={`Monter ${c.nom}`} eteint={!avant} onPress={() => avant && echanger(c.id, avant.id)} />
                <Bouton icone="down" nom={`Descendre ${c.nom}`} eteint={!apres} onPress={() => apres && echanger(c.id, apres.id)} />
                <Bouton icone="star" nom={`Retirer ${c.nom} des favoris`} plein onPress={() => basculerFavorite(c)} />
              </Animated.View>
            );
          })}
        </ScrollView>
      ) : (
        <Attente titre="Aucune chaîne favorite" detail="Dans le guide, garde le doigt appuyé sur une chaîne pour l’ajouter." />
      )}
      <View style={[styles.haut, { paddingTop: top }]}>
        <BoutonVerre icone="left" nom="Retour" trait={2.4} onPress={aller.retour} />
        <Texte taille={28} ligne={34} gras={700} serre={-0.6} accessibilityRole="header">
          Ranger mes chaînes
        </Texte>
      </View>
    </View>
  );
}

function Bouton({ icone, nom, eteint, plein, onPress }: { icone: NomIcone; nom: string; eteint?: boolean; plein?: boolean; onPress: () => void }) {
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={nom} disabled={eteint} onPress={onPress} style={[styles.bouton, eteint && styles.eteint]}>
      <Icone nom={icone} taille={23} trait={2.2} plein={plein} couleur={plein ? couleurs.etoile : couleurs.blanc} />
    </Pressable>
  );
}

const styles = StyleSheet.create({
  page: { flex: 1, backgroundColor: couleurs.fond },
  haut: { position: 'absolute', top: 0, left: 0, right: 0, paddingHorizontal: MARGE, paddingBottom: 10, flexDirection: 'row', alignItems: 'center', gap: 14, backgroundColor: couleurs.fond },
  rang: { height: 68, paddingLeft: MARGE, paddingRight: 12, flexDirection: 'row', alignItems: 'center' },
  logo: { width: 74, height: 50, borderRadius: 10, backgroundColor: 'rgba(255,255,255,.12)', alignItems: 'center', justifyContent: 'center', overflow: 'hidden' },
  nom: { flex: 1, marginLeft: 14 },
  bouton: { width: 46, height: 48, alignItems: 'center', justifyContent: 'center' },
  eteint: { opacity: 0.28 },
});
