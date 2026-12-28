import { Image } from 'expo-image';
import { StyleSheet, View } from 'react-native';
import { aLaTaille } from '@/domaine/images';
import { aller } from '@/ecrans/aller';
import { telecommande, useEnCours, useNomTele } from '@/etat/tele';
import { couleurs } from '@/theme';
import { Appui } from './Appui';
import { Icone } from './Icone';
import { Texte } from './Texte';

/** Ce que passe la télé, au-dessus de la barre d’onglets ; ouvre la télécommande. */
export function MiniTele({ etroit }: { etroit?: boolean }) {
  const media = useEnCours((e) => e.media);
  const joue = useEnCours((e) => e.joue);
  const nom = useNomTele();
  if (!media) return null;
  const chaine = media.genre === 'direct' || media.genre === 'rejeu';
  return (
    <View style={styles.ligne}>
      <Appui nom={`Télécommande : ${media.titre}, sur ${nom}`} onPress={() => aller.televiser()} style={styles.ouvrir}>
        {media.image ? <Image source={aLaTaille(media.image, 'vignette')} contentFit={chaine ? 'contain' : 'cover'} style={styles.image} /> : <Icone nom="cast" taille={22} />}
        <View style={styles.textes}>
          <Texte taille={15} ligne={19} gras={600} uneLigne maxFontSizeMultiplier={1.1}>
            {media.titre}
          </Texte>
          {!etroit && (
            <Texte taille={13} ligne={17} couleur={couleurs.secondaire} uneLigne maxFontSizeMultiplier={1.1}>
              Sur {nom}
            </Texte>
          )}
        </View>
      </Appui>
      <Appui nom={joue ? 'Pause' : 'Lecture'} onPress={() => telecommande().basculer()} style={styles.bouton}>
        <Icone nom={joue ? 'pause' : 'play'} taille={22} />
      </Appui>
    </View>
  );
}

const styles = StyleSheet.create({
  ligne: { flex: 1, flexDirection: 'row', alignItems: 'center', paddingLeft: 14, paddingRight: 6 },
  ouvrir: { flex: 1, flexDirection: 'row', alignItems: 'center', gap: 11, minHeight: 44 },
  image: { width: 34, height: 34, borderRadius: 7 },
  textes: { flex: 1 },
  bouton: { width: 48, height: 44, alignItems: 'center', justifyContent: 'center' },
});
