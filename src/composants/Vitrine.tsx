import { Image } from 'expo-image';
import { useEffect } from 'react';
import { Pressable, StyleSheet, useWindowDimensions, View } from 'react-native';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import Animated, { runOnJS, useAnimatedStyle, useReducedMotion, useSharedValue, withTiming } from 'react-native-reanimated';
import { LinearGradient } from 'expo-linear-gradient';
import { etiquettes, type Film, type Serie } from '@/domaine/catalogue';
import type { Une } from '@/domaine/choix';
import { aLaTaille } from '@/domaine/images';
import { duree } from '@/domaine/temps';
import { episodeAVoir } from '@/domaine/reprise';
import { useFicheFilm, useFicheSerie, type FicheComplete } from '@/etat/fiches';
import { usePreferences } from '@/etat/preferences';
import { aller } from '@/ecrans/aller';
import { couleurs, MARGE } from '@/theme';
import { Appui } from './Appui';
import { Fondu } from './Fondu';
import { Icone } from './Icone';
import { Texte } from './Texte';
import { BoutonVerre } from './Verre';

interface Props {
  une: Une[];
  rang: number;
  onRang: (rang: number) => void;
}

/** Grande image du haut de l’accueil : on glisse d’un titre à l’autre. */
export function Vitrine({ une, rang, onRang }: Props) {
  const { height } = useWindowDimensions();
  const hauteur = Math.round(height * 0.722);
  const changer = (de: number) => onRang((rang + de + une.length) % une.length);
  const glisser = Gesture.Pan()
    .activeOffsetX([-18, 18])
    .failOffsetY([-14, 14])
    .onEnd((e) => {
      if (Math.abs(e.translationX) > 34) runOnJS(changer)(e.translationX < 0 ? 1 : -1);
    });
  const active = une[rang];
  if (!active) return null;
  return (
    <GestureDetector gesture={glisser}>
      <View style={{ height: hauteur }} accessibilityLabel="À la une">
        <Fondu de={0.5} a={0.97} style={StyleSheet.absoluteFill}>
          {une.map((u, i) => (Math.min(Math.abs(i - rang), une.length - Math.abs(i - rang)) <= 1 ? <Planche key={u.oeuvre.id} une={u} visible={i === rang} hauteur={hauteur} /> : null))}
          <LinearGradient colors={['rgba(0,0,0,.44)', 'transparent']} style={styles.haut} />
        </Fondu>
        <Legende key={active.oeuvre.id} une={active} />
        <View style={styles.points}>
          {une.map((u, i) => (
            <Pressable key={u.oeuvre.id} accessibilityRole="button" accessibilityLabel={u.oeuvre.titre} accessibilityState={{ selected: i === rang }} onPress={() => onRang(i)} style={styles.zonePoint}>
              <View style={[styles.point, i === rang && styles.pointActif]} />
            </Pressable>
          ))}
        </View>
      </View>
    </GestureDetector>
  );
}

function useFicheUne(une: Une): FicheComplete {
  const film = useFicheFilm(une.genre === 'film' ? une.oeuvre : undefined);
  const serie = useFicheSerie(une.genre === 'serie' ? une.oeuvre : undefined);
  return une.genre === 'film' ? film : serie;
}

const fondDe = (oeuvre: Film | Serie, fiche: FicheComplete) => (fiche.tmdb && fiche.fond) || (('fond' in oeuvre ? oeuvre.fond : undefined) ?? fiche.fond);

function Planche({ une, visible, hauteur }: { une: Une; visible: boolean; hauteur: number }) {
  const { width } = useWindowDimensions();
  const calme = useReducedMotion();
  const fiche = useFicheUne(une);
  const fond = fondDe(une.oeuvre, fiche);
  const affiche = une.oeuvre.affiche ?? fiche.affiche;
  const opacite = useSharedValue(visible ? 1 : 0);
  useEffect(() => {
    opacite.value = withTiming(visible ? 1 : 0, { duration: calme ? 0 : 520 });
  }, [visible, calme, opacite]);
  const anime = useAnimatedStyle(() => ({ opacity: opacite.value }));
  return (
    <Animated.View style={[StyleSheet.absoluteFill, anime]}>
      {fond ? (
        <Image source={aLaTaille(fond, 'plein')} placeholder={aLaTaille(fond, 'vignette')} placeholderContentFit="cover" contentFit="cover" transition={240} style={{ width, height: hauteur }} />
      ) : (
        <AfficheSeule affiche={affiche} largeur={width} hauteur={hauteur} montree={!fiche.chargement} />
      )}
    </Animated.View>
  );
}

/** Sans grande image : l’affiche au centre, sur son propre reflet flou. */
function AfficheSeule({ affiche, largeur, hauteur, montree }: { affiche?: string; largeur: number; hauteur: number; montree: boolean }) {
  if (!affiche) return null;
  const petite = Math.min(230, largeur * 0.54);
  return (
    <>
      <Image source={aLaTaille(affiche, 'vignette')} blurRadius={38} contentFit="cover" style={{ position: 'absolute', top: -50, left: -50, width: largeur + 100, height: hauteur + 60 }} />
      {montree && (
        <View style={[styles.ombre, { top: hauteur * 0.17, left: (largeur - petite) / 2, width: petite, height: petite * 1.5 }]}>
          <Image source={aLaTaille(affiche, 'affiche')} contentFit="cover" transition={200} style={[StyleSheet.absoluteFill, styles.arrondi]} />
        </View>
      )}
    </>
  );
}

function Legende({ une }: { une: Une }) {
  const { oeuvre, genre } = une;
  const cle = `${genre}:${oeuvre.id}`;
  const fiche = useFicheUne(une);
  const dansListe = usePreferences((e) => e.maListe.includes(cle));
  const avancements = usePreferences((e) => e.avancements);
  const basculer = usePreferences((e) => e.basculerListe);
  const versions = genre === 'serie' ? (fiche.episodes?.[0]?.versions ?? oeuvre.versions) : oeuvre.versions;
  const infos = [(fiche.genres ?? ('genres' in oeuvre ? (oeuvre.genres as string[] | undefined) : undefined))?.[0], oeuvre.annee, genre === 'film' && fiche.duree ? duree(fiche.duree) : undefined].filter(Boolean);
  const qualite = etiquettes(versions)[0];
  const lire = () => {
    if (genre === 'film') return aller.lireFilm(oeuvre.id);
    const suite = episodeAVoir(fiche.episodes ?? [], avancements, oeuvre.id);
    if (suite) aller.lireEpisode(oeuvre.id, suite.episode.saison, suite.episode.numero);
    else aller.serie(oeuvre.id);
  };
  return (
    <>
      <View pointerEvents="none" style={styles.legende}>
        <Texte taille={42} ligne={44} gras={700} serre={-1.2} numberOfLines={3} adjustsFontSizeToFit minimumFontScale={0.6} accessibilityRole="header" style={styles.titre}>
          {oeuvre.titre}
        </Texte>
        <View style={styles.infos}>
          {infos.map((i) => (
            <Texte key={String(i)} taille={16} ligne={20} gras={500}>
              {i}
            </Texte>
          ))}
          {qualite && <Etiquette nom={qualite} />}
        </View>
      </View>
      <View style={styles.boutons}>
        <Appui onPress={lire} nom={`Lecture, ${oeuvre.titre}`} style={styles.lecture}>
          <Icone nom="play" taille={21} couleur={couleurs.encre} />
          <Texte taille={18} gras={600} couleur={couleurs.encre}>
            Lecture
          </Texte>
        </Appui>
        <BoutonVerre icone={dansListe ? 'check' : 'plus'} nom={dansListe ? 'Retirer de ma liste' : 'Ajouter à ma liste'} selectionne={dansListe} taille={52} tailleIcone={24} trait={2.1} onPress={() => basculer(cle)} />
        <BoutonVerre icone="info" nom="Voir la fiche" taille={52} tailleIcone={25} onPress={() => (genre === 'film' ? aller.film(oeuvre.id) : aller.serie(oeuvre.id))} />
      </View>
    </>
  );
}

/** « 4K », « VF »… */
export function Etiquette({ nom }: { nom: string }) {
  return (
    <View style={styles.etiquette}>
      <Texte taille={13} ligne={18} gras={600} maxFontSizeMultiplier={1}>
        {nom}
      </Texte>
    </View>
  );
}

const styles = StyleSheet.create({
  haut: { position: 'absolute', left: 0, right: 0, top: 0, height: 170 },
  ombre: { position: 'absolute', borderRadius: 14, boxShadow: '0 24px 60px rgba(0,0,0,.5)' },
  arrondi: { borderRadius: 14 },
  legende: { position: 'absolute', left: MARGE, right: MARGE, bottom: 134 },
  titre: { textShadowColor: 'rgba(0,0,0,.35)', textShadowRadius: 18 },
  infos: { marginTop: 12, flexDirection: 'row', alignItems: 'center', gap: 12 },
  boutons: { position: 'absolute', left: MARGE, right: MARGE, bottom: 66, flexDirection: 'row', gap: 10 },
  lecture: { flex: 1, height: 52, borderRadius: 26, backgroundColor: couleurs.blanc, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 8 },
  points: { position: 'absolute', left: 0, right: 0, bottom: 14, flexDirection: 'row', justifyContent: 'center' },
  zonePoint: { width: 34, height: 44, alignItems: 'center', justifyContent: 'center' },
  point: { width: 6, height: 6, borderRadius: 3, backgroundColor: 'rgba(255,255,255,.5)' },
  pointActif: { width: 20, backgroundColor: couleurs.blanc },
  etiquette: { borderRadius: 5, paddingHorizontal: 6, borderWidth: 1, borderColor: 'rgba(255,255,255,.6)' },
});
