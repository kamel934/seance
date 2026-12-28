import { Image } from 'expo-image';
import { StyleSheet, View } from 'react-native';
import { aLaTaille, teinte } from '@/domaine/images';
import type { Acteur } from '@/domaine/tmdb';
import { couleurs } from '@/theme';
import { Rangee } from './Rangee';
import { Texte } from './Texte';

const PHOTO = 92;

/** Les acteurs, leur visage et leur rôle. */
export function Acteurs({ acteurs }: { acteurs: Acteur[] }) {
  return (
    <Rangee
      titre="Avec"
      haut={28}
      donnees={acteurs}
      cle={(a) => `${a.id}:${a.role ?? ''}`}
      rendre={(a) => (
        <View accessible accessibilityLabel={a.role ? `${a.nom}, dans le rôle de ${a.role}` : a.nom} style={styles.acteur}>
          <View style={[styles.photo, { backgroundColor: teinte(a.nom) }]}>
            {a.photo ? (
              <Image source={aLaTaille(a.photo, 'vignette')} contentFit="cover" contentPosition={{ top: '20%', left: '50%' }} transition={160} style={StyleSheet.absoluteFill} />
            ) : (
              <Texte taille={26} ligne={32} gras={600} maxFontSizeMultiplier={1}>
                {a.nom
                  .split(/\s+/)
                  .map((m) => m.charAt(0))
                  .slice(0, 2)
                  .join('')}
              </Texte>
            )}
          </View>
          <Texte taille={14} ligne={18} gras={600} centre numberOfLines={2}>
            {a.nom}
          </Texte>
          {a.role ? (
            <Texte taille={13} ligne={17} couleur={couleurs.secondaire} centre numberOfLines={2}>
              {a.role}
            </Texte>
          ) : null}
        </View>
      )}
    />
  );
}

const styles = StyleSheet.create({
  acteur: { width: PHOTO + 8, alignItems: 'center' },
  photo: { width: PHOTO, height: PHOTO, borderRadius: PHOTO / 2, overflow: 'hidden', alignItems: 'center', justifyContent: 'center', marginBottom: 9 },
});
