import { StyleSheet, View } from 'react-native';
import { Ligne } from '@/composants/Ligne';
import { Texte } from '@/composants/Texte';
import type { Piste } from '@/domaine/seance';
import { couleurs } from '@/theme';

interface Props {
  audio: Piste[];
  sousTitres: Piste[];
  onAudio: (cle: string) => void;
  onSousTitre: (cle: string | undefined) => void;
}

/** Choix de la langue et des sous-titres de la vidéo en cours. */
export function Langues({ audio, sousTitres, onAudio, onSousTitre }: Props) {
  return (
    <>
      <Titre>Langue</Titre>
      <View style={styles.groupe}>
        {audio.length ? audio.map((p) => <Ligne key={p.cle} nom={p.nom} actif={p.active} onPress={() => onAudio(p.cle)} />) : <Seule>Cette vidéo n’a qu’une seule piste audio.</Seule>}
      </View>
      <Titre>Sous-titres</Titre>
      <View style={styles.groupe}>
        {sousTitres.length ? (
          <>
            <Ligne nom="Désactivés" actif={!sousTitres.some((p) => p.active)} onPress={() => onSousTitre(undefined)} />
            {sousTitres.map((p) => (
              <Ligne key={p.cle} nom={p.nom} actif={p.active} onPress={() => onSousTitre(p.cle)} />
            ))}
          </>
        ) : (
          <Seule>Aucun sous-titre dans cette vidéo.</Seule>
        )}
      </View>
    </>
  );
}

export const Titre = ({ children }: { children: string }) => (
  <Texte taille={20} ligne={28} gras={700} serre={-0.3} accessibilityRole="header" style={styles.titre}>
    {children}
  </Texte>
);

export const Seule = ({ children }: { children: string }) => (
  <Texte taille={15} ligne={21} couleur={couleurs.secondaire} style={styles.seule}>
    {children}
  </Texte>
);

const styles = StyleSheet.create({
  titre: { marginHorizontal: 14, marginBottom: 6 },
  groupe: { marginBottom: 16 },
  seule: { marginHorizontal: 14, marginBottom: 4 },
});
