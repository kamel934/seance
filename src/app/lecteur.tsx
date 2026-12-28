import { LinearGradient } from 'expo-linear-gradient';
import { router, useLocalSearchParams } from 'expo-router';
import { StatusBar } from 'expo-status-bar';
import { useEffect, useRef, useState } from 'react';
import { ActivityIndicator, StyleSheet, View } from 'react-native';
import Animated, { FadeIn, FadeOut } from 'react-native-reanimated';
import { useShallow } from 'zustand/shallow';
import { Appui } from '@/composants/Appui';
import { Curseur } from '@/composants/Curseur';
import { Icone } from '@/composants/Icone';
import { useMarges } from '@/composants/marges';
import { Surface } from '@/composants/Surface';
import { Texte } from '@/composants/Texte';
import { BoutonVerre, Verre } from '@/composants/Verre';
import { decrireVersion } from '@/domaine/catalogue';
import { memeLecture, type EtatLecture, type Media } from '@/domaine/seance';
import { minutage } from '@/domaine/temps';
import { aller } from '@/ecrans/aller';
import { ChoixTele } from '@/ecrans/lecture/ChoixTele';
import { Langues, Titre } from '@/ecrans/lecture/Langues';
import { Panneau } from '@/ecrans/lecture/Panneau';
import { PanneLecture } from '@/ecrans/lecture/PanneLecture';
import { Reglages } from '@/ecrans/lecture/Reglages';
import { Suivant } from '@/ecrans/lecture/Suivant';
import { Toucher } from '@/ecrans/lecture/Toucher';
import { useVersTele } from '@/ecrans/lecture/useVersTele';
import { useCommandes } from '@/ecrans/lecture/useCommandes';
import { remettreDroit, usePaysage } from '@/ecrans/lecture/usePaysage';
import { useIndex } from '@/etat/catalogue';
import { useFicheSerie } from '@/etat/fiches';
import { lecteur, petiteFenetre, useLecteur, useTenir } from '@/etat/lecteur';
import { mediaEpisode, mediaFilm } from '@/etat/medias';
import { mediaLocal, useTelechargement } from '@/etat/telechargements';

type Params = { film?: string; serie?: string; saison?: string; numero?: string };

const NOMS = { langues: 'Langue et sous-titres', reglages: 'Vitesse et qualité', tele: 'Regarder sur' };

const fermer = () => void remettreDroit().then(aller.retour);

/** Film, épisode ou programme à revoir, en plein écran. */
export default function Lecteur() {
  useTenir();
  usePaysage();
  const probleme = useOuvrir(useLocalSearchParams<Params>());
  useVersTele();
  const { media, essai, phase, panne, joue, audio, sousTitres, vitesse } = useLecteur(useShallow(({ position: _p, charge: _c, duree: _d, ...e }) => e));
  const [panneau, setPanneau] = useState<'langues' | 'reglages' | 'tele'>();
  const [remplir, setRemplir] = useState(false);
  const [glisse, setGlisse] = useState<number>();
  const { top, left, right, bottom } = useMarges();
  const bords = { left: Math.max(left, 20), right: Math.max(right, 20) };
  const fini = phase === 'fin';
  // Le titre et Fermer restent là tant que les premières images ne sont pas arrivées.
  const demarrage = useLecteur((e) => e.phase === 'chargement' && !e.duree);
  const { visibles, toucher, basculer } = useCommandes(demarrage || !joue || !!panneau || glisse !== undefined);

  // Rien après ce film : on revient à sa fiche.
  const suivant = media?.suivant;
  useEffect(() => {
    if (fini && !suivant) fermer();
  }, [fini, suivant]);

  if (probleme || (phase === 'panne' && panne))
    return (
      <View style={styles.page}>
        <StatusBar hidden />
        <PanneLecture panne={probleme ?? panne ?? { titre: '', detail: '' }} autre={{ nom: 'Fermer', onPress: fermer }} />
      </View>
    );

  const version = essai && decrireVersion(essai.version);
  const sousTitre = media?.sousTitre ?? [version?.image, version?.langue.toLowerCase()].filter(Boolean).join(', ');
  const attend = phase === 'chargement' || phase === 'repos';
  const enchainer = () => suivant && router.setParams({ film: undefined, serie: suivant.id, saison: String(suivant.saison), numero: String(suivant.numero) });
  return (
    <View style={styles.page}>
      <StatusBar hidden />
      {!fini && <Surface remplir={remplir} style={StyleSheet.absoluteFill} />}
      <Toucher
        onToucher={basculer}
        onSauter={lecteur.sauter}
        onRemplir={setRemplir}
      />
      {attend && !visibles && (
        <View pointerEvents="none" style={[StyleSheet.absoluteFill, styles.centre]}>
          <ActivityIndicator size="large" color="#fff" />
        </View>
      )}
      {visibles && !fini && (
        <Animated.View pointerEvents="box-none" entering={FadeIn.duration(180)} exiting={FadeOut.duration(220)} style={StyleSheet.absoluteFill}>
          <LinearGradient pointerEvents="none" colors={['rgba(0,0,0,.55)', 'transparent', 'transparent', 'rgba(0,0,0,.66)']} locations={[0, 0.34, 0.54, 1]} style={StyleSheet.absoluteFill} />
          <View pointerEvents="box-none" style={[styles.tete, bords, { top: Math.max(top, 20) }]}>
            <BoutonVerre icone="close" nom="Fermer le lecteur" tailleIcone={21} trait={2.3} onPress={fermer} />
            <View pointerEvents="none" style={styles.titres}>
              <Texte taille={19} ligne={23} gras={600} serre={-0.2} uneLigne accessibilityRole="header">
                {media?.titre}
              </Texte>
              {sousTitre ? (
                <Texte taille={15} ligne={19} couleur="rgba(255,255,255,.86)" uneLigne>
                  {sousTitre}
                </Texte>
              ) : null}
            </View>
            <BoutonVerre icone="pip" nom="Image dans l’image" onPress={petiteFenetre} />
            <BoutonVerre icone="captions" nom="Langue et sous-titres" onPress={() => setPanneau('langues')} />
            <BoutonVerre icone="gear" nom="Vitesse et qualité" actif={vitesse !== 1} onPress={() => setPanneau('reglages')} />
            <BoutonVerre icone="cast" nom="Regarder sur la télé" onPress={() => setPanneau('tele')} />
          </View>
          <View pointerEvents="box-none" style={[StyleSheet.absoluteFill, styles.centre, styles.milieu]}>
            <BoutonVerre
              icone="back10"
              nom="Reculer de 10 secondes"
              taille={64}
              tailleIcone={34}
              trait={1.7}
              onPress={() => {
                lecteur.sauter(-10);
                toucher();
              }}
            />
            {attend ? (
              <View style={[styles.attente, styles.centre]}>
                <ActivityIndicator size="large" color="#fff" />
              </View>
            ) : (
              <BoutonVerre
                icone={joue ? 'pause' : 'play'}
                nom={joue ? 'Pause' : 'Lecture'}
                taille={88}
                tailleIcone={42}
                onPress={() => {
                  lecteur.basculer();
                  toucher();
                }}
              />
            )}
            <BoutonVerre
              icone="fwd10"
              nom="Avancer de 10 secondes"
              taille={64}
              tailleIcone={34}
              trait={1.7}
              onPress={() => {
                lecteur.sauter(10);
                toucher();
              }}
            />
          </View>
          {suivant && (
            <Appui onPress={enchainer} style={[styles.suivant, { right: bords.right, bottom: Math.max(bottom, 20) + 58 }]}>
              <Verre interactif style={styles.boutonSuivant}>
                <Icone nom="next" taille={20} />
                <Texte taille={16} gras={600}>
                  Épisode suivant
                </Texte>
              </Verre>
            </Appui>
          )}
          <Position glisse={glisse} onGlisse={setGlisse} style={[bords, { bottom: Math.max(bottom, 20) }]} />
        </Animated.View>
      )}
      {fini && suivant && <Suivant suivant={suivant} onLire={enchainer} onFermer={fermer} />}
      {panneau && (
        <Panneau nom={NOMS[panneau]} onFermer={() => setPanneau(undefined)}>
          {panneau === 'langues' ? (
            <Langues audio={audio} sousTitres={sousTitres} onAudio={lecteur.choisirAudio} onSousTitre={lecteur.choisirSousTitre} />
          ) : panneau === 'reglages' ? (
            <Reglages langues={false} />
          ) : (
            <>
              <Titre>Regarder sur</Titre>
              <ChoixTele cible={media} onIphone={() => setPanneau(undefined)} />
            </>
          )}
        </Panneau>
      )}
    </View>
  );
}

/** Temps écoulé, barre à glisser, temps restant. */
function Position({ glisse, onGlisse, style }: { glisse?: number; onGlisse: (v: number | undefined) => void; style: object[] }) {
  const { position, duree, charge }: EtatLecture = useLecteur();
  const ici = glisse === undefined ? position : glisse * duree;
  return (
    <View style={[styles.position, style]}>
      <Texte taille={16} gras={500} maxFontSizeMultiplier={1} style={[styles.temps, styles.chiffres]}>
        {minutage(ici)}
      </Texte>
      <Curseur
        valeur={duree ? position / duree : 0}
        charge={duree ? charge / duree : 0}
        nom="Position"
        lu={minutage(position)}
        pas={duree ? 10 / duree : 0}
        onGlisse={onGlisse}
        onChoix={(v) => lecteur.aller(v * duree)}
        bulle={(v, x) => (
          <View pointerEvents="none" style={[styles.bulle, { left: x - 50 }]}>
            <Texte taille={20} gras={600} centre maxFontSizeMultiplier={1} style={styles.chiffres}>
              {minutage(v * duree)}
            </Texte>
          </View>
        )}
        style={styles.barre}
      />
      <Texte taille={16} gras={500} maxFontSizeMultiplier={1} style={[styles.temps, styles.chiffres, styles.reste]}>
        {duree ? `−${minutage(duree - ici)}` : ''}
      </Texte>
    </View>
  );
}

/** Ouvre ce que demande l’adresse ; sans paramètre, garde la vidéo déjà ouverte. */
function useOuvrir({ film, serie, saison, numero }: Params) {
  const index = useIndex();
  const f = film ? index.films.get(film) : undefined;
  const s = serie ? index.series.get(serie) : undefined;
  const fiche = useFicheSerie(s);
  const ouvert = useRef<string>(undefined);
  const enCours = useLecteur((e) => e.media?.cle);
  const cle = film ? `film:${film}` : serie ? `serie:${serie}:${saison}:${numero}` : undefined;
  const garde = useTelechargement(cle ?? '')?.etat === 'fini';
  // Sans réseau, un titre gardé sur l’iPhone n’attend pas longtemps la fiche du serveur.
  const [presse, setPresse] = useState(false);
  useEffect(() => {
    const minuterie = setTimeout(() => setPresse(true), 3_000);
    return () => {
      clearTimeout(minuterie);
      setPresse(false);
    };
  }, [cle]);
  const local = garde && (film ? !f : !s || presse || !fiche.chargement);

  useEffect(() => {
    let media: Media | undefined;
    if (f) media = mediaFilm(f);
    else if (s && fiche.episodes) media = mediaEpisode(s, fiche.episodes, Number(saison), Number(numero));
    if (!media && local && cle) media = mediaLocal(cle);
    // Le catalogue peut être rafraîchi pendant la lecture, ou la vidéo déjà ouverte ailleurs : on ne recommence pas.
    if (!media || ouvert.current === media.cle) return;
    ouvert.current = media.cle;
    if (!memeLecture(useLecteur.getState().media, media)) lecteur.ouvrir(media);
  }, [f, s, fiche.episodes, saison, numero, local, cle]);

  // Une actualisation peut retirer un titre pendant qu’on le regarde : la vidéo, elle, continue.
  if (garde || (enCours && enCours === cle)) return undefined;
  if (film && !f) return { titre: 'Ce film n’est plus dans tes sources', detail: 'Le fournisseur l’a peut-être retiré ou renommé.', definitive: true };
  if (serie && !s) return { titre: 'Cette série n’est plus dans tes sources', detail: 'Le fournisseur l’a peut-être retirée ou renommée.', definitive: true };
  if (s && !fiche.chargement && !fiche.episodes?.some((e) => e.saison === Number(saison) && e.numero === Number(numero)))
    return { titre: fiche.panne ? 'Les épisodes n’ont pas pu être chargés' : 'Cet épisode n’est plus proposé', detail: fiche.panne ? 'Le serveur ne répond pas. Ferme, puis réessaie dans un instant.' : 'Le fournisseur l’a peut-être retiré ou renuméroté.', definitive: true };
  return undefined;
}

const styles = StyleSheet.create({
  page: { flex: 1, backgroundColor: '#000' },
  centre: { alignItems: 'center', justifyContent: 'center' },
  tete: { position: 'absolute', height: 46, flexDirection: 'row', alignItems: 'center', gap: 10 },
  titres: { flex: 1, paddingLeft: 6 },
  milieu: { flexDirection: 'row', gap: 54 },
  attente: { width: 88, height: 88 },
  suivant: { position: 'absolute' },
  boutonSuivant: { height: 46, borderRadius: 23, paddingLeft: 15, paddingRight: 18, flexDirection: 'row', alignItems: 'center', gap: 8 },
  position: { position: 'absolute', height: 44, flexDirection: 'row', alignItems: 'center', gap: 16 },
  temps: { width: 66 },
  reste: { width: 74, textAlign: 'right' },
  chiffres: { fontVariant: ['tabular-nums'] },
  barre: { flex: 1 },
  bulle: { position: 'absolute', bottom: 38, width: 100, alignItems: 'center' },
});
