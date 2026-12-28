import { Image } from 'expo-image';
import { LinearGradient } from 'expo-linear-gradient';
import { useState } from 'react';
import { StyleSheet, View } from 'react-native';
import type { Chaine } from '@/domaine/catalogue';
import { aLaTaille, teinte } from '@/domaine/images';
import { progression, type Avancement } from '@/domaine/reprise';
import { heure, reste } from '@/domaine/temps';
import { programmeA, useMaintenant, useProgrammes } from '@/etat/guide';
import { couleurs } from '@/theme';
import { Appui } from './Appui';
import { Barre } from './Barre';
import { Texte } from './Texte';

/** Film ou épisode commencé. */
export function CarteReprise({ reprise: r, image, onPress, onLongPress }: { reprise: Avancement; image?: string; onPress: () => void; onLongPress: () => void }) {
  const episode = r.genre === 'episode' ? `S${r.saison} É${r.numero}` : '';
  const suite = r.position ? reste(r.position, r.duree) : 'à suivre';
  const detail = episode ? `${episode}, ${suite}` : suite.charAt(0).toUpperCase() + suite.slice(1);
  return (
    <Appui nom={`Reprendre ${r.titre}, ${detail}`} onPress={onPress} onLongPress={onLongPress} style={styles.reprise}>
      <View style={[styles.imageReprise, { backgroundColor: teinte(r.titre) }]}>
        {image ? <Image source={aLaTaille(image, 'affiche')} contentFit="cover" contentPosition={{ top: '30%', left: '50%' }} transition={160} style={StyleSheet.absoluteFill} /> : null}
        <LinearGradient colors={['transparent', 'rgba(0,0,0,.6)']} style={styles.ombre} />
        {r.position > 0 && <Barre part={progression(r)} style={styles.barreReprise} />}
      </View>
      <Texte taille={16} ligne={20} gras={600} uneLigne style={styles.nom}>
        {r.titre}
      </Texte>
      <Texte taille={14} ligne={19} couleur={couleurs.secondaire} uneLigne>
        {detail}
      </Texte>
    </Appui>
  );
}

/** Logo d’une chaîne ; son nom si l’image manque ou ne se charge pas. */
export function Logo({ chaine, largeur, hauteur, taille = 15 }: { chaine: Pick<Chaine, 'nom' | 'logo'>; largeur: number; hauteur: number; taille?: number }) {
  const [rate, setRate] = useState<string>();
  const texte = (
    <Texte taille={taille} ligne={taille + 3} gras={700} centre numberOfLines={2} maxFontSizeMultiplier={1} style={{ maxWidth: largeur }}>
      {chaine.nom}
    </Texte>
  );
  const { logo } = chaine;
  if (!logo || rate === logo) return texte;
  return <Image source={logo} recyclingKey={logo} contentFit="contain" transition={120} onError={() => setRate(logo)} style={{ width: largeur, height: hauteur }} accessibilityLabel={chaine.nom} />;
}

/** Chaîne et programme en cours. */
export function CarteChaine({ chaine, onPress }: { chaine: Chaine; onPress: () => void }) {
  const maintenant = useMaintenant();
  const p = programmeA(useProgrammes(chaine), maintenant);
  return (
    <Appui nom={p ? `${chaine.nom} : ${p.titre}` : chaine.nom} onPress={onPress} style={styles.chaine}>
      <View style={styles.imageChaine}>
        <Logo chaine={chaine} largeur={104} hauteur={52} taille={18} />
        {p && <Barre part={(maintenant - p.debut) / (p.fin - p.debut)} style={styles.barreChaine} />}
      </View>
      <Texte taille={16} ligne={20} gras={600} uneLigne style={styles.nom}>
        {p?.titre ?? chaine.nom}
      </Texte>
      <Texte taille={14} ligne={19} couleur={couleurs.secondaire} uneLigne>
        {p ? `Jusqu’à ${heure(p.fin)}` : 'En direct'}
      </Texte>
    </Appui>
  );
}

/** Catégorie illustrée. */
export function Tuile({ nom, detail, image, largeur, hauteur = 94, onPress }: { nom: string; detail?: string; image?: string; largeur?: number; hauteur?: number; onPress: () => void }) {
  return (
    <Appui nom={detail ? `${nom}, ${detail}` : nom} onPress={onPress} style={[styles.tuile, { height: hauteur, backgroundColor: image ? teinte(nom) : couleurs.surface }, largeur ? { width: largeur } : styles.souple]}>
      {image ? (
        <>
          <Image source={aLaTaille(image, 'affiche')} recyclingKey={image} contentFit="cover" contentPosition={{ top: '28%', left: '50%' }} transition={160} style={StyleSheet.absoluteFill} />
          <LinearGradient colors={['rgba(0,0,0,.1)', 'rgba(0,0,0,.76)']} locations={[0.1, 1]} style={StyleSheet.absoluteFill} />
        </>
      ) : null}
      <Texte taille={17} ligne={20} gras={600} numberOfLines={2}>
        {nom}
      </Texte>
      {detail ? (
        <Texte taille={14} ligne={18} couleur="rgba(255,255,255,.86)" uneLigne>
          {detail}
        </Texte>
      ) : null}
    </Appui>
  );
}

const styles = StyleSheet.create({
  reprise: { width: 226 },
  imageReprise: { height: 127, borderRadius: 12, overflow: 'hidden' },
  ombre: { position: 'absolute', left: 0, right: 0, bottom: 0, height: 56 },
  barreReprise: { position: 'absolute', left: 12, right: 12, bottom: 11 },
  nom: { marginTop: 9 },
  chaine: { width: 156 },
  imageChaine: { height: 88, borderRadius: 12, overflow: 'hidden', backgroundColor: 'rgba(255,255,255,.11)', alignItems: 'center', justifyContent: 'center', paddingBottom: 9 },
  barreChaine: { position: 'absolute', left: 12, right: 12, bottom: 9, backgroundColor: 'rgba(255,255,255,.2)' },
  tuile: { borderRadius: 12, overflow: 'hidden', justifyContent: 'flex-end', paddingHorizontal: 12, paddingBottom: 10 },
  souple: { flex: 1 },
});
