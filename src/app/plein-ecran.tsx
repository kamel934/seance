import { LinearGradient } from 'expo-linear-gradient';
import { StatusBar } from 'expo-status-bar';
import { useEffect, useState } from 'react';
import { ActivityIndicator, StyleSheet, useWindowDimensions, View } from 'react-native';
import Animated, { FadeIn, FadeOut, SlideInLeft, SlideOutLeft } from 'react-native-reanimated';
import { useShallow } from 'zustand/shallow';
import { Appui } from '@/composants/Appui';
import { Barre } from '@/composants/Barre';
import { Logo } from '@/composants/Cartes';
import { useMarges } from '@/composants/marges';
import { Surface } from '@/composants/Surface';
import { Texte } from '@/composants/Texte';
import { BoutonVerre } from '@/composants/Verre';
import type { Chaine } from '@/domaine/catalogue';
import { voisine } from '@/domaine/direct';
import { heure } from '@/domaine/temps';
import { aller } from '@/ecrans/aller';
import { ChoixTele } from '@/ecrans/lecture/ChoixTele';
import { Titre } from '@/ecrans/lecture/Langues';
import { ListeChaines } from '@/ecrans/lecture/ListeChaines';
import { Panneau } from '@/ecrans/lecture/Panneau';
import { PanneLecture } from '@/ecrans/lecture/PanneLecture';
import { Reglages } from '@/ecrans/lecture/Reglages';
import { Toucher } from '@/ecrans/lecture/Toucher';
import { useVersTele } from '@/ecrans/lecture/useVersTele';
import { useCommandes } from '@/ecrans/lecture/useCommandes';
import { remettreDroit, usePaysage } from '@/ecrans/lecture/usePaysage';
import { indexer, useCatalogue } from '@/etat/catalogue';
import { chaineParDefaut, idChaine, mettreLeSon, regarder, useGroupe } from '@/etat/direct';
import { basculerFavorite, useFavorite } from '@/etat/favoris';
import { programmeA, useMaintenant, useProgrammes } from '@/etat/guide';
import { lecteur, useLecteur, useTenir } from '@/etat/lecteur';
import { couleurs } from '@/theme';

const fermer = () => void remettreDroit().then(aller.retour);

/** Une chaîne en plein écran, avec la liste des autres à portée de pouce. */
export default function PleinEcran() {
  useTenir();
  usePaysage();
  const catalogue = useCatalogue();
  const { liste } = useGroupe();
  useVersTele();
  const { media, phase, panne, joue, muet } = useLecteur(useShallow(({ position: _p, charge: _c, duree: _d, ...e }) => e));
  const chaine = indexer(catalogue).chaines.get(idChaine(media) ?? '');
  const { width, height } = useWindowDimensions();
  const { top, left, right, bottom } = useMarges();
  const [panneau, setPanneau] = useState<'reglages' | 'tele'>();
  const [remplir, setRemplir] = useState(false);
  const { visibles, toucher, basculer } = useCommandes(!joue || !!panneau);

  // En plein écran, on veut le son ; et une chaîne, même si l’on arrive ici directement.
  const absente = !idChaine(media);
  useEffect(() => {
    const c = absente ? chaineParDefaut(catalogue) : undefined;
    if (c) regarder(c);
    else mettreLeSon(true);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [absente]);

  const zapper = (sens: 1 | -1) => {
    const c = chaine && voisine(liste, chaine.id, sens);
    if (c) regarder(c);
    toucher();
  };

  // Couché : la liste à gauche, le programme en bas à droite. Debout : l’un sous l’autre.
  const couche = width > height;
  const bords = { left: Math.max(left, 20), right: Math.max(right, 20) };
  const image = (width * 9) / 16;
  const haut = Math.max(top, 16);
  const cadre = couche ? StyleSheet.absoluteFill : { position: 'absolute' as const, left: 0, right: 0, top: haut + 60, height: image };
  const placeListe = couche ? { left: 0, top: haut, bottom: 0, width: bords.left + 336 } : { left: 0, right: 0, bottom: 0, top: haut + image + 210 };
  const placeInfos = couche ? { left: bords.left + 368, right: bords.right, bottom: Math.max(bottom, 24) } : { left: bords.left, right: bords.right, top: haut + image + 76 };

  return (
    <View style={styles.page}>
      <StatusBar hidden />
      {phase !== 'panne' && <Surface remplir={remplir} style={cadre} />}
      <Toucher onToucher={basculer} onGlisser={zapper} onRemplir={setRemplir} />
      {phase === 'chargement' && chaine && (
        <View pointerEvents="none" style={[cadre, styles.centre, visibles && couche && { left: placeInfos.left }]}>
          <Logo chaine={chaine} largeur={200} hauteur={90} taille={30} />
          <ActivityIndicator color="#fff" style={styles.tourne} />
        </View>
      )}
      {phase === 'panne' && panne && (
        <View pointerEvents="box-none" style={[cadre, visibles && couche && { left: placeInfos.left }]}>
          <PanneLecture panne={panne} />
        </View>
      )}
      {visibles && (
        <View pointerEvents="box-none" style={StyleSheet.absoluteFill}>
          <Animated.View pointerEvents="none" entering={FadeIn.duration(180)} exiting={FadeOut.duration(220)} style={StyleSheet.absoluteFill}>
            {couche && <LinearGradient colors={['rgba(8,9,12,.86)', 'rgba(8,9,12,.86)', 'rgba(8,9,12,.42)', 'transparent']} locations={[0, 0.28, 0.46, 0.62]} start={{ x: 0, y: 0 }} end={{ x: 1, y: 0 }} style={StyleSheet.absoluteFill} />}
            {couche && <LinearGradient colors={['rgba(0,0,0,.42)', 'transparent', 'transparent', 'rgba(0,0,0,.72)']} locations={[0, 0.3, 0.52, 1]} style={StyleSheet.absoluteFill} />}
          </Animated.View>
          <Animated.View entering={SlideInLeft.duration(260)} exiting={SlideOutLeft.duration(220)} style={[styles.pose, placeListe]}>
            <ListeChaines enCours={chaine?.id} gauche={bords.left} onChaine={regarder} onToucher={toucher} style={styles.pleine} />
          </Animated.View>
          <Animated.View pointerEvents="box-none" entering={FadeIn.duration(180)} exiting={FadeOut.duration(220)} style={[styles.pose, styles.tete, { right: bords.right, top: haut }]}>
            <BoutonVerre icone="guide" nom="Voir le guide TV" onPress={() => void remettreDroit().then(() => (chaine ? aller.chaine(chaine.id) : aller.retour()))} />
            <BoutonVerre icone={muet ? 'mute' : 'audio'} nom={muet ? 'Mettre le son' : 'Couper le son'} selectionne={muet} onPress={() => mettreLeSon(muet)} />
            {chaine && <EtoileChaine chaine={chaine} />}
            <BoutonVerre icone="gear" nom="Qualité, langue et sous-titres" onPress={() => setPanneau('reglages')} />
            <BoutonVerre icone="cast" nom="Regarder sur la télé" onPress={() => setPanneau('tele')} />
            <BoutonVerre icone="close" nom="Fermer le lecteur" tailleIcone={21} trait={2.3} onPress={fermer} />
          </Animated.View>
          {chaine && (
            <Animated.View pointerEvents="box-none" entering={FadeIn.duration(180)} exiting={FadeOut.duration(220)} style={[styles.pose, styles.infos, placeInfos]}>
              <CeQuiPasse chaine={chaine} etat={joue || phase === 'panne' ? 'En direct' : 'En pause'} vif={joue} />
              {phase !== 'panne' &&
                (joue ? (
                  <BoutonVerre icone="pause" nom="Pause" taille={58} tailleIcone={28} onPress={() => lecteur.basculer()} />
                ) : (
                  <Appui onPress={() => lecteur.versDirect()} style={styles.retour}>
                    <Texte gras={600} couleur={couleurs.encre}>
                      Revenir au direct
                    </Texte>
                  </Appui>
                ))}
            </Animated.View>
          )}
        </View>
      )}
      {panneau && (
        <Panneau nom={panneau === 'tele' ? 'Regarder sur' : 'Qualité, langue et sous-titres'} onFermer={() => setPanneau(undefined)}>
          {panneau === 'tele' ? (
            <>
              <Titre>Regarder sur</Titre>
              <ChoixTele cible={media} onIphone={() => setPanneau(undefined)} />
            </>
          ) : (
            <Reglages />
          )}
        </Panneau>
      )}
    </View>
  );
}

function EtoileChaine({ chaine }: { chaine: Chaine }) {
  const favorite = useFavorite(chaine.id);
  return <BoutonVerre icone="star" nom="Chaîne favorite" plein={favorite} couleur={favorite ? couleurs.etoile : undefined} selectionne={favorite} onPress={() => basculerFavorite(chaine)} />;
}

/** Programme en cours, son avancement, et le suivant. */
function CeQuiPasse({ chaine, etat, vif }: { chaine: Chaine; etat: string; vif: boolean }) {
  const maintenant = useMaintenant();
  const programmes = useProgrammes(chaine);
  const p = programmeA(programmes, maintenant);
  const suivant = p && programmes?.find((x) => x.debut >= p.fin);
  return (
    <View pointerEvents="none" style={styles.pleine}>
      <View style={styles.etat}>
        <View style={[styles.point, vif && styles.pointVif]} />
        <Texte taille={16} ligne={20} gras={600}>
          {etat}
        </Texte>
      </View>
      <Texte taille={28} ligne={34} gras={700} serre={-0.7} uneLigne accessibilityRole="header" style={styles.titre}>
        {p?.titre ?? chaine.nom}
      </Texte>
      {p && (
        <>
          <Texte taille={16} ligne={21} couleur="rgba(255,255,255,.86)" uneLigne style={styles.quand}>
            {chaine.nom}, de {heure(p.debut)} à {heure(p.fin)}
          </Texte>
          <Barre part={(maintenant - p.debut) / (p.fin - p.debut)} fond="rgba(255,255,255,.3)" />
          <Texte taille={15} ligne={19} couleur="rgba(255,255,255,.8)" uneLigne style={styles.suite}>
            {suivant ? `Ensuite, à ${heure(suivant.debut)} : ${suivant.titre}` : ' '}
          </Texte>
        </>
      )}
    </View>
  );
}

const styles = StyleSheet.create({
  page: { flex: 1, backgroundColor: '#000' },
  pleine: { flex: 1 },
  centre: { alignItems: 'center', justifyContent: 'center' },
  tourne: { marginTop: 18 },
  pose: { position: 'absolute' },
  tete: { flexDirection: 'row', gap: 10 },
  infos: { flexDirection: 'row', alignItems: 'flex-end', gap: 18 },
  retour: { height: 54, borderRadius: 27, paddingHorizontal: 20, backgroundColor: couleurs.blanc, justifyContent: 'center' },
  etat: { flexDirection: 'row', alignItems: 'center', gap: 7 },
  point: { width: 8, height: 8, borderRadius: 4, backgroundColor: 'rgba(255,255,255,.7)' },
  pointVif: { backgroundColor: couleurs.rouge },
  titre: { marginTop: 5 },
  quand: { marginTop: 2, marginBottom: 11 },
  suite: { marginTop: 9 },
});
