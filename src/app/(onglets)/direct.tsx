import { Image } from 'expo-image';
import { LinearGradient } from 'expo-linear-gradient';
import { router, useFocusEffect, useIsFocused, useLocalSearchParams, usePathname } from 'expo-router';
import { useCallback, useEffect, useState } from 'react';
import { ActivityIndicator, Pressable, StyleSheet, useWindowDimensions, View } from 'react-native';
import { useShallow } from 'zustand/shallow';
import { Appui } from '@/composants/Appui';
import { Attente } from '@/composants/Attente';
import { Barre } from '@/composants/Barre';
import { Logo } from '@/composants/Cartes';
import { Fondu } from '@/composants/Fondu';
import { Icone } from '@/composants/Icone';
import { useMarges } from '@/composants/marges';
import { Puces, type Puce } from '@/composants/Puces';
import { Rappel } from '@/composants/Rappel';
import { Surface } from '@/composants/Surface';
import { Texte } from '@/composants/Texte';
import { BoutonVerre } from '@/composants/Verre';
import type { Chaine } from '@/domaine/catalogue';
import { heure, quand, reste } from '@/domaine/temps';
import { aller } from '@/ecrans/aller';
import { ARevoir } from '@/ecrans/ARevoir';
import { Chargement } from '@/ecrans/Chargement';
import { Guide } from '@/ecrans/Guide';
import { indexer, useCatalogue, useToutCharge } from '@/etat/catalogue';
import { chaineParDefaut, idChaine, mettreLeSon, regarder, sonMis, useGroupe, useGroupes } from '@/etat/direct';
import { basculerFavorite, useFavorite } from '@/etat/favoris';
import { programmeA, useMaintenant, useProgrammes } from '@/etat/guide';
import { lecteur, tenir, useLecteur } from '@/etat/lecteur';
import { useEnCours, useMoyen, useNomTele } from '@/etat/tele';
import { couleurs, MARGE } from '@/theme';

export default function Direct() {
  const { chaine: demandee, categorie } = useLocalSearchParams<{ chaine?: string; categorie?: string }>();
  const catalogue = useCatalogue();
  const { chaines } = indexer(catalogue);
  const { groupe, liste, choisir } = useGroupe();
  const groupes = useGroupes();
  const toutCharge = useToutCharge();
  const surTele = !!useMoyen();
  const enCours = useEnCours((e) => idChaine(e.media));
  const { top } = useMarges();
  const { width } = useWindowDimensions();
  const maintenant = useMaintenant();
  const visible = useIsFocused();
  /** La feuille « Regarder sur » laisse voir l’image derrière elle. */
  const montre = usePathname() === '/diffusion' || visible;
  /** Programme à venir, montré au-dessus de la grille à la place de ce qui passe. */
  const [futur, setFutur] = useState<{ chaine: string; debut: number }>();

  // Une chaîne ou une catégorie demandée depuis un autre écran.
  const [recue, setRecue] = useState<string>();
  if (demandee !== recue) {
    setRecue(demandee);
    setFutur(undefined);
  }
  useEffect(() => {
    const c = chaines.get(demandee ?? '');
    if (!c) {
      // Un vieux rappel, pour une chaîne retirée ou masquée : on passe à autre chose.
      if (demandee && toutCharge) router.setParams({ chaine: undefined });
      return;
    }
    regarder(c);
    if (!liste.includes(c)) choisir('toutes');
    router.setParams({ chaine: undefined });
  }, [demandee, chaines, liste, choisir, toutCharge]);
  useEffect(() => {
    if (!categorie) return;
    choisir(categorie);
    router.setParams({ categorie: undefined });
  }, [categorie, choisir]);

  // L’aperçu vit tant que cet écran, ou le plein écran ouvert depuis ici, est visible.
  useFocusEffect(
    useCallback(() => tenir(), []),
  );
  useEffect(() => {
    if (!visible || demandee || enCours || surTele) return;
    const c = chaineParDefaut(catalogue);
    if (c) regarder(c, { son: false });
  }, [visible, demandee, enCours, surTele, catalogue]);

  if (!catalogue.chaines.length)
    return (
      <View style={styles.page}>
        <Chargement repli={<Attente titre="Aucune chaîne" detail="Cette source ne propose pas de chaîne en direct dans les langues choisies." />} />
      </View>
    );

  const aLImage = chaines.get(enCours ?? '') ?? chaineParDefaut(catalogue);
  const montree = chaines.get(futur?.chaine ?? '') ?? aLImage;
  const toucher = (c: Chaine) => {
    if (c.id === enCours && !futur && (surTele || sonMis())) return surTele ? aller.televiser() : aller.pleinEcran();
    setFutur(undefined);
    regarder(c);
  };
  const puces: Puce[] = [{ cle: 'categories', nom: 'Catégories', icone: 'list', onPress: () => aller.categories('direct') }, ...(groupe === 'favoris' && liste.length > 1 ? [{ cle: 'ranger', nom: 'Ranger', icone: 'sort' as const, onPress: aller.favoris }] : []), ...groupes.map((g) => ({ ...g, active: g.cle === groupe, onPress: () => choisir(g.cle) }))];
  const hauteur = Math.round((width * 9) / 16);
  const haut = Math.max(0, top - 2);

  return (
    <View style={styles.page}>
      <Fondu de={0.2} a={0.96} style={[styles.halo, { height: haut + hauteur + 120 }]}>
        <Image source={aLImage?.logo} blurRadius={60} contentFit="cover" transition={450} style={styles.flou} />
      </Fondu>
      <Apercu chaine={aLImage} visible={montre} style={{ marginTop: haut, height: hauteur }} />
      {montree && <Programmation chaine={montree} debut={futur?.debut} maintenant={maintenant} />}
      <View style={styles.puces}>
        <Puces puces={puces} />
      </View>
      {liste.length ? (
        <Guide
          key={groupe}
          chaines={liste}
          maintenant={maintenant}
          enCours={aLImage?.id}
          choix={futur ?? (aLImage && { chaine: aLImage.id })}
          onChaine={toucher}
          onProgramme={(c, p) => (p.debut > maintenant ? setFutur({ chaine: c.id, debut: p.debut }) : toucher(c))}
        />
      ) : groupe === 'favoris' ? (
        <Attente titre="Aucune chaîne favorite" detail="Touche l’étoile à côté du programme, ou garde le doigt appuyé sur une chaîne du guide." action={{ nom: 'Voir toutes les chaînes', onPress: () => choisir('toutes') }} />
      ) : (
        <Attente titre="Aucune chaîne ici" />
      )}
    </View>
  );
}

/** Petite vidéo en haut de l’écran ; la toucher l’agrandit. */
function Apercu({ chaine, visible, style }: { chaine?: Chaine; visible: boolean; style: { marginTop: number; height: number } }) {
  const { phase, panne, muet, media } = useLecteur(useShallow(({ position: _p, charge: _c, duree: _d, ...e }) => e));
  const moyen = useMoyen();
  const nom = useNomTele();
  const passe = useEnCours((e) => e.media);
  if (moyen)
    return (
      <Appui nom={passe ? 'Ouvrir la télécommande' : `Connecté à ${nom}`} onPress={() => aller.televiser()} style={[styles.apercu, styles.centre, style]}>
        {chaine && passe?.genre === 'direct' ? <Logo chaine={chaine} largeur={170} hauteur={80} taille={26} /> : null}
        <View style={styles.televisee}>
          <Icone nom={moyen === 'AirPlay' ? 'airplay' : 'cast'} taille={22} />
          <Texte taille={16} gras={600}>
            {passe && passe.genre !== 'direct' ? `${passe.titre}, sur ${nom}` : passe ? `Sur ${nom}` : `Connecté à ${nom}`}
          </Texte>
        </View>
        <Texte taille={15} ligne={20} couleur={couleurs.secondaire}>
          {passe?.genre === 'direct' ? 'Touche ici pour la télécommande' : 'Touche une chaîne pour la voir sur la télé'}
        </Texte>
      </Appui>
    );
  const montre = media?.genre === 'direct';
  return (
    <View style={[styles.apercu, style]}>
      {visible && montre && phase !== 'panne' && <Surface style={StyleSheet.absoluteFill} />}
      {(!montre || phase === 'chargement' || phase === 'repos') && (
        <View style={[StyleSheet.absoluteFill, styles.centre]}>{chaine && <Logo chaine={chaine} largeur={190} hauteur={100} taille={28} />}</View>
      )}
      <LinearGradient colors={['transparent', 'rgba(0,0,0,.55)']} style={styles.ombre} />
      <Pressable accessibilityRole="button" accessibilityLabel={`Regarder ${chaine?.nom ?? 'la chaîne'} en plein écran`} onPress={() => aller.pleinEcran()} style={StyleSheet.absoluteFill} />
      {phase === 'panne' && panne && (
        <View style={[StyleSheet.absoluteFill, styles.centre, styles.panne]}>
          <Texte taille={18} ligne={23} gras={600} centre>
            {panne.titre}
          </Texte>
          <Texte taille={15} ligne={20} couleur="rgba(255,255,255,.8)" centre>
            {panne.detail}
          </Texte>
          {!panne.definitive && (
            <Appui onPress={() => lecteur.reessayer()} style={styles.reessayer}>
              <Texte taille={16} gras={600} couleur={couleurs.encre}>
                Réessayer
              </Texte>
            </Appui>
          )}
        </View>
      )}
      {phase !== 'panne' && (
        <View pointerEvents="none" style={styles.etat}>
          {phase === 'lecture' ? <View style={styles.point} /> : <ActivityIndicator size="small" color={couleurs.blanc} />}
          <Texte taille={16} ligne={20} gras={600}>
            {phase === 'lecture' ? 'En direct' : 'Connexion…'}
          </Texte>
        </View>
      )}
      <View pointerEvents="box-none" style={styles.boutons}>
        <BoutonVerre
          icone={muet ? 'mute' : 'audio'}
          nom={muet ? 'Mettre le son' : 'Couper le son'}
          selectionne={muet}
          taille={44}
          tailleIcone={21}
          onPress={() => mettreLeSon(muet)}
        />
        <BoutonVerre icone="cast" nom="Regarder sur la télé" taille={44} tailleIcone={21} onPress={() => aller.televiser()} />
        <BoutonVerre icone="expand" nom="Plein écran" taille={44} tailleIcone={21} trait={2} onPress={() => aller.pleinEcran()} />
      </View>
    </View>
  );
}

/** Le programme choisi : son titre, son heure, et l’étoile, le rappel ou les programmes à revoir. */
function Programmation({ chaine, debut, maintenant }: { chaine: Chaine; debut?: number; maintenant: number }) {
  const programmes = useProgrammes(chaine);
  const favorite = useFavorite(chaine.id);
  const [aRevoir, setARevoir] = useState(false);
  const futur = debut ? programmes?.find((p) => p.debut === debut && p.debut > maintenant) : undefined;
  const p = futur ?? programmeA(programmes, maintenant);
  const detail = !p ? (programmes ? 'Pas de programme annoncé' : ' ') : futur ? `${quand(p.debut, p.fin, maintenant)} sur ${chaine.nom}` : `${heure(p.debut)} à ${heure(p.fin)}, ${reste((maintenant - p.debut) / 1000, (p.fin - p.debut) / 1000)}`;
  return (
    <View style={styles.programmation}>
      <View style={styles.infos}>
        <View style={styles.logo}>
          <Logo chaine={chaine} largeur={62} hauteur={36} taille={13} />
        </View>
        <View style={styles.textes}>
          <Texte taille={20} ligne={25} gras={600} serre={-0.3} uneLigne accessibilityRole="header">
            {p?.titre ?? chaine.nom}
          </Texte>
          <Texte taille={15} ligne={20} couleur="rgba(255,255,255,.76)" uneLigne>
            {detail}
          </Texte>
        </View>
        {futur ? (
          <Rappel large chaine={chaine} programme={futur} />
        ) : (
          <>
            {!!chaine.rejeu && (
              <Pressable accessibilityRole="button" accessibilityLabel="Programmes à revoir" onPress={() => setARevoir(true)} style={styles.icone}>
                <Icone nom="restart" taille={24} />
              </Pressable>
            )}
            <Pressable accessibilityRole="button" accessibilityLabel="Chaîne favorite" accessibilityState={{ selected: favorite }} onPress={() => basculerFavorite(chaine)} style={styles.icone}>
              <Icone nom="star" taille={25} couleur={favorite ? couleurs.etoile : couleurs.blanc} plein={favorite} />
            </Pressable>
          </>
        )}
      </View>
      <Barre part={p && !futur ? (maintenant - p.debut) / (p.fin - p.debut) : 0} style={styles.barre} />
      <ARevoir chaine={chaine} ouverte={aRevoir} onFermer={() => setARevoir(false)} />
    </View>
  );
}

const styles = StyleSheet.create({
  page: { flex: 1 },
  halo: { position: 'absolute', left: 0, right: 0, top: 0, overflow: 'hidden' },
  flou: { ...StyleSheet.absoluteFill, opacity: 0.55 },
  apercu: { backgroundColor: '#0d0e11', overflow: 'hidden' },
  centre: { alignItems: 'center', justifyContent: 'center', gap: 8 },
  televisee: { marginTop: 10, flexDirection: 'row', alignItems: 'center', gap: 9 },
  panne: { paddingHorizontal: 40, backgroundColor: 'rgba(13,14,17,.94)' },
  reessayer: { marginTop: 8, height: 44, borderRadius: 22, paddingHorizontal: 22, backgroundColor: couleurs.blanc, justifyContent: 'center' },
  ombre: { position: 'absolute', left: 0, right: 0, bottom: 0, height: 90 },
  etat: { position: 'absolute', left: MARGE, bottom: 16, flexDirection: 'row', alignItems: 'center', gap: 7 },
  point: { width: 8, height: 8, borderRadius: 4, backgroundColor: couleurs.rouge },
  boutons: { position: 'absolute', right: 16, bottom: 10, flexDirection: 'row', gap: 10 },
  programmation: { height: 86, paddingTop: 12 },
  infos: { height: 52, paddingLeft: MARGE, paddingRight: 12, flexDirection: 'row', alignItems: 'center', gap: 12 },
  logo: { width: 74, height: 48, borderRadius: 10, backgroundColor: 'rgba(255,255,255,.12)', alignItems: 'center', justifyContent: 'center', overflow: 'hidden' },
  textes: { flex: 1, gap: 1 },
  icone: { width: 44, height: 48, alignItems: 'center', justifyContent: 'center' },
  barre: { marginTop: 10, marginHorizontal: MARGE, backgroundColor: 'rgba(255,255,255,.18)' },
  puces: { height: 50 },
});
