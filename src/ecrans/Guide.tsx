import { FlashList } from '@shopify/flash-list';
import { memo, useMemo, useState } from 'react';
import { Pressable, StyleSheet, useWindowDimensions, View } from 'react-native';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import Animated, { cancelAnimation, runOnJS, useAnimatedReaction, useAnimatedStyle, useDerivedValue, useSharedValue, withDecay, withTiming, type SharedValue } from 'react-native-reanimated';
import { Logo } from '@/composants/Cartes';
import { Icone } from '@/composants/Icone';
import { Texte } from '@/composants/Texte';
import { useBas } from '@/composants/useBas';
import type { Chaine } from '@/domaine/catalogue';
import { decouper, DEMI_HEURE, demiHeure, largeurDe, type Case } from '@/domaine/direct';
import { heure } from '@/domaine/temps';
import type { Programme } from '@/domaine/xtream';
import { basculerFavorite, useFavorite } from '@/etat/favoris';
import { useGuide, useGuideVisible } from '@/etat/guide';
import { couleurs } from '@/theme';

const COLONNE = 92;
const HAUTEUR = 62;
const ECART = 4;
const PAS = largeurDe(DEMI_HEURE);
const DEMI_HEURES = 48;
const LARGEUR = PAS * DEMI_HEURES;
/** Place à garder pour lire un titre quand le début du programme est sorti de l’écran. */
const TITRE = 84;

interface Props {
  chaines: Chaine[];
  maintenant: number;
  /** Chaîne à l’image. */
  enCours?: string;
  /** Programme montré au-dessus de la grille. */
  choix?: { chaine: string; debut?: number };
  onChaine: (c: Chaine) => void;
  onProgramme: (c: Chaine, p: Programme) => void;
}

/** Guide TV : une ligne par chaîne, une colonne par demi-heure. Les lignes glissent ensemble. */
export function Guide({ chaines, maintenant, enCours, choix, onChaine, onProgramme }: Props) {
  const bas = useBas();
  const { width } = useWindowDimensions();
  const debut = demiHeure(maintenant);
  const x = useSharedValue(0);
  const depart = useSharedValue(0);
  const max = Math.max(0, LARGEUR - (width - COLONNE));
  const [tranche, setTranche] = useState(0);
  // Seules les cases proches de l’écran existent vraiment.
  useAnimatedReaction(
    () => Math.floor(x.get() / PAS / 2),
    (a, b) => {
      if (a !== b) runOnJS(setTranche)(a);
    },
  );
  const fenetre = { de: tranche * PAS * 2 - PAS * 2, a: tranche * PAS * 2 + width + PAS * 2 };

  const glisser = Gesture.Pan()
    .activeOffsetX([-10, 10])
    .failOffsetY([-12, 12])
    .onBegin(() => {
      cancelAnimation(x);
      depart.set(x.get());
    })
    .onUpdate((e) => {
      x.set(Math.min(max, Math.max(0, depart.get() - e.translationX)));
    })
    .onEnd((e) => {
      x.set(withDecay({ velocity: -e.velocityX, clamp: [0, max] }));
    });
  const suit = useAnimatedStyle(() => ({ transform: [{ translateX: -x.get() }] }));

  const voir = useGuideVisible('grille');

  return (
    <View style={styles.page}>
      <View style={styles.heures}>
        <Pressable accessibilityRole="button" accessibilityLabel={`Revenir à maintenant, ${heure(maintenant)}`} onPress={() => x.set(withTiming(0, { duration: 350 }))} style={styles.heure}>
          <Texte taille={14} ligne={34} gras={600} couleur={couleurs.rougeTexte} maxFontSizeMultiplier={1}>
            {heure(maintenant)}
          </Texte>
        </Pressable>
        <View style={styles.coupe}>
          <Animated.View style={[styles.echelle, suit]}>
            {Array.from({ length: DEMI_HEURES }, (_, i) => (
              <Texte key={i} taille={14} ligne={34} gras={500} couleur="rgba(255,255,255,.7)" maxFontSizeMultiplier={1} style={styles.repere}>
                {heure(debut + i * DEMI_HEURE)}
              </Texte>
            ))}
          </Animated.View>
        </View>
      </View>
      <GestureDetector gesture={glisser}>
        <View style={styles.page}>
          <FlashList
            data={chaines}
            extraData={[maintenant, tranche, enCours, choix, width]}
            keyExtractor={(c) => c.id}
            renderItem={({ item }) => (
              <Rang
                chaine={item}
                debut={debut}
                maintenant={maintenant}
                de={fenetre.de}
                a={fenetre.a}
                x={x}
                active={item.id === enCours}
                choisi={choix?.chaine === item.id ? (choix.debut ?? 0) : undefined}
                onChaine={onChaine}
                onProgramme={onProgramme}
              />
            )}
            onViewableItemsChanged={voir}
            viewabilityConfig={{ itemVisiblePercentThreshold: 20, minimumViewTime: 200 }}
            contentInsetAdjustmentBehavior="never"
            showsVerticalScrollIndicator={false}
            contentContainerStyle={{ paddingBottom: bas }}
          />
        </View>
      </GestureDetector>
    </View>
  );
}

interface PropsRang {
  chaine: Chaine;
  debut: number;
  maintenant: number;
  de: number;
  a: number;
  x: SharedValue<number>;
  active: boolean;
  /** Début du programme choisi ; 0 : celui qui passe en ce moment. */
  choisi?: number;
  onChaine: (c: Chaine) => void;
  onProgramme: (c: Chaine, p: Programme) => void;
}

const Rang = memo(function Rang({ chaine, debut, maintenant, de, a, x, active, choisi, onChaine, onProgramme }: PropsRang) {
  const programmes = useGuide((e) => e[chaine.id]);
  const favorite = useFavorite(chaine.id);
  const cases = useMemo(() => decouper(programmes ?? [], debut, debut + DEMI_HEURES * DEMI_HEURE), [programmes, debut]);
  const suit = useAnimatedStyle(() => ({ transform: [{ translateX: -x.get() }] }));
  const heureQuIlEst = largeurDe(maintenant - debut);
  return (
    <View style={styles.rang}>
      <Pressable accessibilityRole="button" accessibilityLabel={chaine.nom} accessibilityHint="Appui long : ajouter aux favoris ou en retirer" onPress={() => onChaine(chaine)} onLongPress={() => basculerFavorite(chaine)} style={styles.chaine}>
        <View style={[styles.logo, active && styles.active]}>
          <Logo chaine={chaine} largeur={60} hauteur={40} taille={13} />
          {favorite && (
            <View style={styles.etoile}>
              <Icone nom="star" taille={13} plein couleur={couleurs.etoile} />
            </View>
          )}
        </View>
      </Pressable>
      <View style={styles.coupe}>
        <Animated.View style={[styles.cases, suit]}>
          <View style={[styles.trait, { left: heureQuIlEst }]} />
          {cases.map((c) => {
            if (c.x + c.largeur < de || c.x > a) return null;
            const p = c.programme;
            const enCours = !!p && p.debut <= maintenant && p.fin > maintenant;
            return <CaseGuide key={c.x} place={c} x={x} trait={heureQuIlEst - c.x} enCours={enCours || !p} choisie={choisi !== undefined && (choisi ? p?.debut === choisi : enCours || (!programmes?.length && !p))} nom={chaine.nom} onPress={() => (p ? onProgramme(chaine, p) : onChaine(chaine))} />;
          })}
        </Animated.View>
      </View>
    </View>
  );
});

interface PropsCase {
  place: Case;
  x: SharedValue<number>;
  enCours: boolean;
  /** Où passe le trait de l’heure, depuis le bord de la case. */
  trait: number;
  choisie: boolean;
  nom: string;
  onPress: () => void;
}

function CaseGuide({ place, x, enCours, trait, choisie, nom, onPress }: PropsCase) {
  const { programme: p, x: gauche, largeur } = place;
  // Le titre reste lisible quand le début du programme est passé derrière la colonne des chaînes.
  const retenue = useDerivedValue(() => Math.max(0, Math.min(x.get() - gauche, largeur - TITRE)));
  const colle = useAnimatedStyle(() => ({ transform: [{ translateX: retenue.get() }] }));
  const couleur = choisie ? couleurs.fond : couleurs.blanc;
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ selected: choisie }}
      accessibilityLabel={p ? `${p.titre}, ${heure(p.debut)}, ${nom}` : `${nom}, pas de programme annoncé`}
      onPress={onPress}
      style={[styles.case, { left: gauche, width: largeur - ECART, backgroundColor: choisie ? couleurs.blanc : enCours ? 'rgba(255,255,255,.18)' : 'rgba(255,255,255,.08)' }]}>
      {trait >= 0 && trait < largeur && <View style={[styles.trait, { left: trait }]} />}
      {largeur > 60 && (
        <Animated.View style={[styles.texte, { maxWidth: Math.min(largeur - ECART, 320) }, colle]}>
          <Texte taille={16} ligne={20} gras={600} couleur={couleur} uneLigne maxFontSizeMultiplier={1.1}>
            {p?.titre ?? nom}
          </Texte>
          <Texte taille={14} ligne={18} couleur={choisie ? 'rgba(20,22,27,.74)' : 'rgba(255,255,255,.74)'} uneLigne maxFontSizeMultiplier={1.1} style={styles.quand}>
            {p ? heure(p.debut) : 'Pas de programme annoncé'}
          </Texte>
        </Animated.View>
      )}
    </Pressable>
  );
}

const styles = StyleSheet.create({
  page: { flex: 1 },
  heures: { height: 34, flexDirection: 'row' },
  heure: { width: COLONNE, paddingLeft: 20 },
  coupe: { flex: 1, overflow: 'hidden' },
  echelle: { flexDirection: 'row', width: LARGEUR },
  repere: { width: PAS },
  rang: { height: HAUTEUR + ECART, flexDirection: 'row' },
  chaine: { width: COLONNE, paddingLeft: 14 },
  logo: { width: 70, height: HAUTEUR, borderRadius: 10, alignItems: 'center', justifyContent: 'center', overflow: 'hidden' },
  active: { backgroundColor: 'rgba(255,255,255,.16)' },
  etoile: { position: 'absolute', top: 4, left: 4 },
  cases: { width: LARGEUR, height: HAUTEUR + ECART },
  case: { position: 'absolute', top: 0, height: HAUTEUR, borderRadius: 10, overflow: 'hidden', justifyContent: 'center' },
  texte: { paddingHorizontal: 11 },
  quand: { marginTop: 2 },
  trait: { position: 'absolute', top: 0, bottom: 0, width: 2, backgroundColor: couleurs.rouge },
});
