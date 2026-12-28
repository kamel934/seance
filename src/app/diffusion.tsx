import { Image } from 'expo-image';
import { router, useLocalSearchParams } from 'expo-router';
import { useEffect, useRef, useState } from 'react';
import { ActivityIndicator, StyleSheet, View } from 'react-native';
import { Appui } from '@/composants/Appui';
import { Barre } from '@/composants/Barre';
import { Logo } from '@/composants/Cartes';
import { Curseur } from '@/composants/Curseur';
import { Feuille } from '@/composants/Feuille';
import { Icone, type NomIcone } from '@/composants/Icone';
import { useMarges } from '@/composants/marges';
import { Texte } from '@/composants/Texte';
import { ToucheAirPlay } from '@/composants/ToucheAirPlay';
import { BoutonVerre, Verre } from '@/composants/Verre';
import { voisine } from '@/domaine/direct';
import { aLaTaille, teinte } from '@/domaine/images';
import { memeLecture, type Media } from '@/domaine/seance';
import { heure, minutage } from '@/domaine/temps';
import { aller } from '@/ecrans/aller';
import { ChoixTele } from '@/ecrans/lecture/ChoixTele';
import { Langues } from '@/ecrans/lecture/Langues';
import { indexer, useCatalogue } from '@/etat/catalogue';
import { idChaine, regarder, useGroupe } from '@/etat/direct';
import { programmeA, useMaintenant, useProgrammes } from '@/etat/guide';
import { lecteur, useLecteur, useTenir } from '@/etat/lecteur';
import { mediaDepuisCle } from '@/etat/medias';
import { chromecast, enCours, ouOnEnEst, telecommande, useChromecast, useEnCours, useMoyen, useNomTele } from '@/etat/tele';
import { couleurs } from '@/theme';

type Params = { film?: string; serie?: string; saison?: string; numero?: string; chaine?: string };

/** Continue sur l’iPhone, au même endroit. */
function surIphone(media: Media | undefined) {
  if (!media) return aller.retour();
  if (!memeLecture(useLecteur.getState().media, media)) lecteur.ouvrir(media);
  router.replace(media.genre === 'direct' ? '/plein-ecran' : '/lecteur');
}

/** Regarder sur la télé : le choix de l’appareil, puis la télécommande. */
export default function Diffusion() {
  useTenir();
  const moyen = useMoyen();
  const media = useEnCours((e) => e.media);
  const cible = useCible(useLocalSearchParams<Params>());
  const [choix, setChoix] = useState(false);

  // Une télé est déjà là : ce qu’on vient de choisir y part directement.
  const envoye = useRef<string>(undefined);
  useEffect(() => {
    if (!moyen || !cible || envoye.current === cible.cle) return;
    envoye.current = cible.cle;
    if (!memeLecture(enCours().media, cible)) telecommande().envoyer(ouOnEnEst(cible));
  }, [moyen, cible]);

  // La télé vient d’être choisie, ou perdue.
  const avant = useRef(moyen);
  useEffect(() => {
    const venait = avant.current;
    avant.current = moyen;
    if (venait === moyen) return;
    // Rien à lancer : on retourne choisir un film ou une chaîne.
    if (moyen && !cible && !enCours().media) aller.retour();
    // AirPlay arrêté : la vidéo continue sur l’iPhone.
    if (!moyen && venait === 'AirPlay') surIphone(useLecteur.getState().media);
  }, [moyen, cible]);

  const commande = !!moyen && !!media;
  return (
    <>
      {commande && <Telecommande media={media} onChoix={() => setChoix(true)} />}
      <Feuille ouverte={choix || !commande} titre="Regarder sur" detail={moyen && !media ? 'Choisis un film, un épisode ou une chaîne : il passera sur la télé.' : undefined} onFermer={() => (commande ? setChoix(false) : aller.retour())}>
        <ChoixTele cible={(commande ? media : undefined) ?? cible} onIphone={() => (moyen === 'Chromecast' ? surIphone(chromecast.quitter()) : aller.retour())} onChoix={() => setChoix(false)} />
      </Feuille>
    </>
  );
}

/** Ce que l’adresse demande de lancer, ou ce qui passait sur l’iPhone en arrivant ici. */
function useCible({ film, serie, saison, numero, chaine }: Params): Media | undefined {
  const cle = film ? `film:${film}` : serie ? `serie:${serie}:${saison}:${numero}` : chaine ? `direct:${chaine}` : undefined;
  const [aLArrivee] = useState(() => useLecteur.getState().media);
  const [lue, setLue] = useState<Media>();
  useEffect(() => {
    let utile = true;
    if (cle) void mediaDepuisCle(cle).then((m) => utile && setLue(m));
    return () => void (utile = false);
  }, [cle]);
  return cle ? (lue?.cle === cle ? lue : undefined) : aLArrivee;
}

/** L’iPhone devient la télécommande. */
function Telecommande({ media, onChoix }: { media: Media; onChoix: () => void }) {
  const moyen = useMoyen();
  const nom = useNomTele();
  const { phase, panne, joue, sousTitres, audio } = useEnCours(({ phase, panne, joue, sousTitres, audio }) => ({ phase, panne, joue, sousTitres, audio }));
  const volume = useChromecast((e) => e.volume);
  const { top, bottom } = useMarges();
  const catalogue = useCatalogue();
  const { liste } = useGroupe();
  const [langues, setLangues] = useState(false);
  const chaine = indexer(catalogue).chaines.get(idChaine(media) ?? '');
  const direct = media.genre === 'direct';
  const zapper = (sens: 1 | -1) => {
    const c = chaine && voisine(liste, chaine.id, sens);
    if (c) regarder(c);
  };
  const commande = (icone: NomIcone, nom: string, taille: number, onPress: () => void) => (
    <Appui nom={nom} onPress={onPress} style={styles.commande}>
      <Icone nom={icone} taille={taille} trait={1.7} />
    </Appui>
  );
  return (
    <View style={[styles.page, { paddingTop: Math.max(top, 16), paddingBottom: Math.max(bottom, 16) + 10 }]}>
      <Image source={media.image} blurRadius={70} contentFit="cover" transition={400} style={styles.fond} />
      <View style={styles.voile} />
      <View style={styles.tete}>
        <BoutonVerre icone="down" nom="Réduire la télécommande" tailleIcone={23} trait={2.4} onPress={aller.retour} />
        <View style={styles.lieu}>
          <Texte ligne={21} gras={600} uneLigne>
            {nom.charAt(0).toUpperCase() + nom.slice(1)}
          </Texte>
          <Texte taille={15} ligne={19} couleur="rgba(255,255,255,.8)">
            {moyen}
          </Texte>
        </View>
        <BoutonVerre icone={moyen === 'AirPlay' ? 'airplay' : 'cast'} nom="Changer de télé" onPress={onChoix} />
      </View>

      <View style={styles.milieu}>
        {media.genre === 'film' ? (
          <View style={[styles.affiche, { backgroundColor: teinte(media.titre) }]}>{media.image ? <Image source={aLaTaille(media.image, 'affiche')} contentFit="cover" transition={200} style={StyleSheet.absoluteFill} /> : null}</View>
        ) : (
          <View style={[styles.large, media.genre === 'episode' && { backgroundColor: teinte(media.titre) }]}>
            {media.genre === 'episode' ? media.image ? <Image source={aLaTaille(media.image, 'fond')} contentFit="cover" transition={200} style={StyleSheet.absoluteFill} /> : null : <Logo chaine={{ nom: media.titre, logo: media.image }} largeur={190} hauteur={110} taille={30} />}
          </View>
        )}
      </View>

      {phase === 'panne' && panne ? (
        <View style={styles.panne} accessibilityLiveRegion="polite">
          <Texte taille={22} ligne={28} gras={700} serre={-0.4} centre>
            {panne.titre}
          </Texte>
          <Texte taille={16} ligne={22} couleur="rgba(255,255,255,.8)" centre>
            {panne.detail}
          </Texte>
          {!panne.definitive && (
            <Appui onPress={() => telecommande().reessayer()} style={styles.reessayer}>
              <Texte gras={600} couleur={couleurs.encre}>
                Réessayer
              </Texte>
            </Appui>
          )}
        </View>
      ) : (
        <>
          <Texte taille={26} ligne={32} gras={700} serre={-0.6} centre uneLigne accessibilityRole="header">
            {media.titre}
          </Texte>
          {direct && chaine ? <Programme chaine={chaine} /> : <Avancement sousTitre={media.sousTitre} />}
          <View style={styles.commandes}>
            {direct ? commande('prev', 'Chaîne précédente', 36, () => zapper(-1)) : commande('back10', 'Reculer de 10 secondes', 42, () => telecommande().sauter(-10))}
            <Appui nom={joue ? 'Pause' : 'Lecture'} onPress={() => telecommande().basculer()} style={styles.lire}>
              {phase === 'chargement' ? <ActivityIndicator size="large" color={couleurs.encre} /> : <Icone nom={joue ? 'pause' : 'play'} taille={40} couleur={couleurs.encre} />}
            </Appui>
            {direct ? commande('next', 'Chaîne suivante', 36, () => zapper(1)) : commande('fwd10', 'Avancer de 10 secondes', 42, () => telecommande().sauter(10))}
          </View>
        </>
      )}

      {moyen === 'Chromecast' && (
        <View style={styles.volume}>
          <Icone nom="nosound" taille={22} />
          <Curseur valeur={volume} nom="Volume de la télé" lu={`${Math.round(volume * 100)} %`} pas={0.05} onChoix={(v) => chromecast.regler(v)} style={styles.plein} />
          <Icone nom="audio" taille={22} />
        </View>
      )}
      <View style={styles.bas}>
        <View style={styles.plein}>
          <Appui onPress={() => surIphone(chromecast.quitter())}>
            <Verre interactif style={styles.retour}>
              <Icone nom="phone" taille={22} />
              <Texte gras={600}>Revenir sur l’iPhone</Texte>
            </Verre>
          </Appui>
          {moyen === 'AirPlay' && <ToucheAirPlay />}
        </View>
        {media.suivant && <BoutonVerre icone="next" nom="Épisode suivant" taille={54} tailleIcone={24} onPress={() => telecommande().suivant()} />}
        {(audio.length > 1 || sousTitres.length > 0) && <BoutonVerre icone="captions" nom="Langue et sous-titres" taille={54} tailleIcone={24} onPress={() => setLangues(true)} />}
      </View>
      <Feuille ouverte={langues} titre="Langue et sous-titres" onFermer={() => setLangues(false)}>
        <Langues audio={audio} sousTitres={sousTitres} onAudio={(cle) => telecommande().choisirAudio(cle)} onSousTitre={(cle) => telecommande().choisirSousTitre(cle)} />
      </Feuille>
    </View>
  );
}

/** Position dans un film ou un épisode. */
function Avancement({ sousTitre }: { sousTitre?: string }) {
  const { position, duree } = useEnCours(({ position, duree }) => ({ position, duree }));
  const [glisse, setGlisse] = useState<number>();
  const ici = glisse === undefined ? position : glisse * duree;
  return (
    <>
      <Texte taille={16} ligne={21} couleur="rgba(255,255,255,.8)" centre uneLigne style={styles.sousTitre}>
        {sousTitre ?? ' '}
      </Texte>
      <Curseur valeur={duree ? position / duree : 0} nom="Position" lu={minutage(position)} pas={duree ? 10 / duree : 0} onGlisse={setGlisse} onChoix={(v) => telecommande().aller(v * duree)} style={styles.curseur} />
      <View style={styles.temps}>
        <Texte taille={15} ligne={19} gras={500} couleur="rgba(255,255,255,.84)" style={styles.chiffres}>
          {minutage(ici)}
        </Texte>
        <Texte taille={15} ligne={19} gras={500} couleur="rgba(255,255,255,.84)" style={styles.chiffres}>
          {duree ? `−${minutage(duree - ici)}` : ''}
        </Texte>
      </View>
    </>
  );
}

/** Programme en cours sur la chaîne que montre la télé. */
function Programme({ chaine }: { chaine: Parameters<typeof regarder>[0] }) {
  const maintenant = useMaintenant();
  const p = programmeA(useProgrammes(chaine), maintenant);
  return (
    <>
      <View style={[styles.sousTitre, styles.direct]}>
        <View style={styles.point} />
        <Texte taille={16} ligne={21} couleur="rgba(255,255,255,.8)" uneLigne style={styles.titreDirect}>
          {p?.titre ?? 'En direct'}
        </Texte>
      </View>
      <View style={[styles.curseur, styles.barreDirect]}>
        <Barre part={p ? (maintenant - p.debut) / (p.fin - p.debut) : 0} fond="rgba(255,255,255,.28)" />
      </View>
      <View style={styles.temps}>
        <Texte taille={15} ligne={19} gras={500} couleur="rgba(255,255,255,.84)">
          {p ? heure(p.debut) : ' '}
        </Texte>
        <Texte taille={15} ligne={19} gras={500} couleur="rgba(255,255,255,.84)">
          {p ? heure(p.fin) : ''}
        </Texte>
      </View>
    </>
  );
}

const styles = StyleSheet.create({
  page: { flex: 1, backgroundColor: couleurs.fond, overflow: 'hidden' },
  fond: { ...StyleSheet.absoluteFill, transform: [{ scale: 1.3 }] },
  voile: { ...StyleSheet.absoluteFill, backgroundColor: 'rgba(10,11,14,.58)' },
  tete: { height: 46, paddingHorizontal: 20, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 12 },
  lieu: { flex: 1, alignItems: 'center' },
  milieu: { flex: 1, minHeight: 120, marginVertical: 26, alignItems: 'center', justifyContent: 'center' },
  affiche: { aspectRatio: 2 / 3, maxHeight: 375, height: '100%', borderRadius: 18, overflow: 'hidden', boxShadow: '0 30px 70px rgba(0,0,0,.5)' },
  large: { alignSelf: 'stretch', marginHorizontal: 20, aspectRatio: 16 / 9, borderRadius: 22, overflow: 'hidden', alignItems: 'center', justifyContent: 'center', backgroundColor: 'rgba(255,255,255,.12)' },
  sousTitre: { marginTop: 2, marginHorizontal: 20 },
  direct: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 8 },
  point: { width: 8, height: 8, borderRadius: 4, backgroundColor: couleurs.rouge },
  titreDirect: { flexShrink: 1 },
  curseur: { marginTop: 10, marginHorizontal: 28 },
  barreDirect: { height: 44, justifyContent: 'center' },
  temps: { marginHorizontal: 28, marginTop: -8, flexDirection: 'row', justifyContent: 'space-between' },
  chiffres: { fontVariant: ['tabular-nums'] },
  commandes: { height: 82, marginTop: 14, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 40 },
  commande: { width: 60, height: 60, alignItems: 'center', justifyContent: 'center' },
  lire: { width: 82, height: 82, borderRadius: 41, backgroundColor: couleurs.blanc, alignItems: 'center', justifyContent: 'center' },
  volume: { height: 44, marginTop: 18, marginHorizontal: 28, flexDirection: 'row', alignItems: 'center', gap: 13 },
  plein: { flex: 1 },
  bas: { marginTop: 22, marginHorizontal: 20, flexDirection: 'row', gap: 10 },
  retour: { height: 54, borderRadius: 27, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 9 },
  panne: { minHeight: 190, paddingHorizontal: 32, gap: 8, alignItems: 'center' },
  reessayer: { marginTop: 12, height: 50, borderRadius: 25, paddingHorizontal: 26, backgroundColor: couleurs.blanc, justifyContent: 'center' },
});
