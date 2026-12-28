import { useEffect, useState } from 'react';
import { ActivityIndicator, StyleSheet } from 'react-native';
import { Feuille } from '@/composants/Feuille';
import { Ligne } from '@/composants/Ligne';
import { Texte } from '@/composants/Texte';
import type { Chaine } from '@/domaine/catalogue';
import { heure, jour } from '@/domaine/temps';
import type { Programme } from '@/domaine/xtream';
import { programmesARevoir } from '@/etat/guide';
import { lecteur } from '@/etat/lecteur';
import { mediaRejeu } from '@/etat/medias';
import { couleurs } from '@/theme';
import { aller } from './aller';

/** Programmes passés d’une chaîne que le fournisseur garde quelques jours. */
export function ARevoir({ chaine, ouverte, onFermer }: { chaine: Chaine; ouverte: boolean; onFermer: () => void }) {
  const [lus, setLus] = useState<{ chaine: string; programmes?: Programme[] }>();
  useEffect(() => {
    if (!ouverte) return;
    let utile = true;
    void programmesARevoir(chaine).then(
      (programmes) => utile && setLus({ chaine: chaine.id, programmes }),
      () => utile && setLus({ chaine: chaine.id }),
    );
    return () => void (utile = false);
  }, [ouverte, chaine]);

  const fait = lus?.chaine === chaine.id;
  const programmes = fait ? (lus.programmes?.slice(0, 150) ?? []) : [];
  return (
    <Feuille ouverte={ouverte} titre="À revoir" detail={`${chaine.nom} garde ses programmes ${chaine.rejeu} jour${(chaine.rejeu ?? 0) > 1 ? 's' : ''}.`} onFermer={onFermer}>
      {!fait ? (
        <ActivityIndicator color={couleurs.blanc} style={styles.attente} />
      ) : !programmes.length ? (
        <Texte taille={16} ligne={22} couleur={couleurs.secondaire} style={styles.attente}>
          {lus.programmes ? 'Rien à revoir pour le moment.' : 'Le serveur ne répond pas. Réessaie dans un instant.'}
        </Texte>
      ) : (
        programmes.map((p, i) => {
          const debutDeJour = i === 0 || jour(p.debut) !== jour(programmes[i - 1]?.debut ?? 0);
          return (
            <Ligne
              key={p.debut}
              entete={debutDeJour ? jour(p.debut) : undefined}
              nom={p.titre}
              detail={`${heure(p.debut)} à ${heure(p.fin)}`}
              onPress={() => {
                const media = mediaRejeu(chaine, p);
                if (!media) return;
                onFermer();
                lecteur.ouvrir(media);
                aller.lecteur();
              }}
            />
          );
        })
      )}
    </Feuille>
  );
}

const styles = StyleSheet.create({ attente: { marginHorizontal: 14, marginVertical: 24 } });
