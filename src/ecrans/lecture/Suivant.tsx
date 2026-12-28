import { Image } from 'expo-image';
import { useEffect, useState } from 'react';
import { StyleSheet, View } from 'react-native';
import { Appui } from '@/composants/Appui';
import { Icone } from '@/composants/Icone';
import { Texte } from '@/composants/Texte';
import { aLaTaille, teinte } from '@/domaine/images';
import type { Repere } from '@/domaine/reprise';
import { couleurs } from '@/theme';

const COMPTE = 8;

/** À la fin d’un épisode : le suivant démarre tout seul, sauf si on l’arrête. */
export function Suivant({ suivant, onLire, onFermer }: { suivant: Repere; onLire: () => void; onFermer: () => void }) {
  const [reste, setReste] = useState(COMPTE);
  useEffect(() => {
    const minuterie = setInterval(() => setReste((r) => r - 1), 1_000);
    return () => clearInterval(minuterie);
  }, []);
  const partir = reste <= 0;
  useEffect(() => {
    if (partir) onLire();
    // Une seule fois, quand le compte arrive à zéro.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [partir]);

  return (
    <View style={styles.page}>
      <Appui nom="Lire l’épisode suivant" onPress={onLire} style={[styles.image, { backgroundColor: teinte(suivant.titre) }]}>
        {suivant.image ? <Image source={aLaTaille(suivant.image, 'affiche')} contentFit="cover" transition={160} style={StyleSheet.absoluteFill} /> : null}
        <View style={styles.rond}>
          <Icone nom="play" taille={26} />
        </View>
      </Appui>
      <View style={styles.textes}>
        <Texte taille={16} ligne={21} couleur={couleurs.secondaire}>
          Épisode suivant dans {Math.max(1, reste)} s
        </Texte>
        <Texte taille={24} ligne={30} gras={700} serre={-0.5} numberOfLines={2}>
          {suivant.titreEpisode ?? `Épisode ${suivant.numero}`}
        </Texte>
        <Texte taille={16} ligne={21} couleur={couleurs.secondaire}>
          {suivant.titre}, saison {suivant.saison}, épisode {suivant.numero}
        </Texte>
        <View style={styles.boutons}>
          <Appui onPress={onLire} style={styles.lire}>
            <Texte gras={600} couleur={couleurs.encre}>
              Lire
            </Texte>
          </Appui>
          <Appui onPress={onFermer} style={[styles.lire, styles.fermer]}>
            <Texte gras={600}>Arrêter</Texte>
          </Appui>
        </View>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  page: { ...StyleSheet.absoluteFill, flexDirection: 'row', flexWrap: 'wrap', alignItems: 'center', alignContent: 'center', justifyContent: 'center', gap: 30, paddingHorizontal: 40, backgroundColor: '#0d0e11' },
  image: { width: 320, height: 180, borderRadius: 18, overflow: 'hidden', alignItems: 'center', justifyContent: 'center' },
  rond: { width: 62, height: 62, borderRadius: 31, alignItems: 'center', justifyContent: 'center', backgroundColor: 'rgba(0,0,0,.45)' },
  textes: { width: 320, gap: 4 },
  boutons: { marginTop: 16, flexDirection: 'row', gap: 12 },
  lire: { height: 48, borderRadius: 24, paddingHorizontal: 26, backgroundColor: couleurs.blanc, justifyContent: 'center' },
  fermer: { backgroundColor: 'rgba(255,255,255,.16)' },
});
