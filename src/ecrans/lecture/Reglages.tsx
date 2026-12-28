import { StyleSheet, View } from 'react-native';
import { Ligne } from '@/composants/Ligne';
import { Puces } from '@/composants/Puces';
import { distinctes, type Version } from '@/domaine/catalogue';
import { essaisTele, nomDefinition } from '@/domaine/lecture';
import type { Media } from '@/domaine/seance';
import { lecteur, useLecteur } from '@/etat/lecteur';
import { useSources } from '@/etat/sources';
import { telecommande, useEnCours, useMoyen } from '@/etat/tele';
import { choisirVersion, cleVersion, lisible, useVersion } from '@/etat/versions';
import { LignesVersions } from '../ChoixVersion';
import { Langues, Seule, Titre } from './Langues';

const VITESSES = [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2];
const nomVitesse = (v: number) => (v === 1 ? 'Normale' : `${String(v).replace('.', ',')}×`);

/** Vitesse, qualité, langue et sous-titres de ce qui passe, ici ou sur la télé. */
export function Reglages({ langues = true }: { langues?: boolean }) {
  const { media, vitesse, audio, sousTitres } = useEnCours(({ media, vitesse, audio, sousTitres }) => ({ media, vitesse, audio, sousTitres }));
  if (!media) return null;
  return (
    <>
      {media.genre !== 'direct' && (
        <View style={styles.groupe}>
          <Titre>Vitesse</Titre>
          <Puces marge={14} puces={VITESSES.map((v) => ({ cle: String(v), nom: nomVitesse(v), active: v === vitesse, onPress: () => telecommande().choisirVitesse(v) }))} />
        </View>
      )}
      <Qualite media={media} />
      {langues && <Langues audio={audio} sousTitres={sousTitres} onAudio={(cle) => telecommande().choisirAudio(cle)} onSousTitre={(cle) => telecommande().choisirSousTitre(cle)} />}
    </>
  );
}

/** Les versions du fournisseur, puis les définitions que contient la vidéo elle-même. */
function Qualite({ media }: { media: Media }) {
  const surChromecast = useMoyen() === 'Chromecast';
  const sources = useSources((e) => e.sources);
  const { essai, images, imageMax, image } = useLecteur();
  const genre = media.genre === 'rejeu' ? 'direct' : media.genre;
  const prevue = useVersion(cleVersion(media), genre, media.versions);
  const actuelle = surChromecast ? prevue : (essai?.version ?? prevue);
  const plusieurs = media.genre !== 'rejeu' && distinctes(media.versions).length > 1;
  const definitions = surChromecast ? [] : images;
  const jouable = (v: Version) => (surChromecast ? essaisTele({ genre, versions: [v], choisie: v }, sources).length > 0 : lisible(genre, v));
  const choisir = (v: Version) => {
    choisirVersion(cleVersion(media), v);
    if (v !== actuelle) telecommande().changerVersion(v);
  };
  return (
    <View style={styles.groupe}>
      <Titre>Qualité</Titre>
      {plusieurs && <LignesVersions versions={media.versions} actuelle={actuelle} jouable={jouable} onChoix={choisir} />}
      {definitions.length > 0 && (
        <>
          <Ligne nom="Automatique" detail={image && !imageMax ? `${nomDefinition(image)} en ce moment` : 'Selon ta connexion'} actif={!imageMax} onPress={() => lecteur.choisirImage(undefined)} />
          {definitions.map((d) => (
            <Ligne key={d.hauteur} nom={`${nomDefinition(d)} au maximum`} actif={imageMax?.hauteur === d.hauteur} onPress={() => lecteur.choisirImage(d)} />
          ))}
        </>
      )}
      {!plusieurs && !definitions.length && <Seule>{!surChromecast && image ? `Une seule qualité proposée : ${nomDefinition(image)}.` : 'Une seule qualité proposée.'}</Seule>}
    </View>
  );
}

const styles = StyleSheet.create({
  groupe: { marginBottom: 16 },
});
