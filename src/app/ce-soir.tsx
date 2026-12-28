import { FlashList } from '@shopify/flash-list';
import { Image } from 'expo-image';
import { useState } from 'react';
import { Pressable, StyleSheet, View } from 'react-native';
import { Attente } from '@/composants/Attente';
import { Logo } from '@/composants/Cartes';
import { Icone } from '@/composants/Icone';
import { useMarges } from '@/composants/marges';
import { Rappel } from '@/composants/Rappel';
import { Segments } from '@/composants/Segments';
import { Texte } from '@/composants/Texte';
import { BoutonVerre } from '@/composants/Verre';
import type { Chaine } from '@/domaine/catalogue';
import { aLaTaille } from '@/domaine/images';
import type { Diffuse } from '@/domaine/soir';
import { heure, quand } from '@/domaine/temps';
import { aller } from '@/ecrans/aller';
import { useCatalogue } from '@/etat/catalogue';
import { useMaintenant } from '@/etat/guide';
import { imageDe, useSoir } from '@/etat/soir';
import { couleurs, MARGE } from '@/theme';

type Vue = 'soiree' | 'matchs';

/** Les programmes de la soirée chaîne par chaîne, et les matchs du jour. */
export default function CeSoir() {
  const { top, bottom } = useMarges();
  const { soiree, matchs } = useSoir('page');
  const catalogue = useCatalogue();
  const maintenant = useMaintenant();
  const [vue, setVue] = useState<Vue>('soiree');
  const liste = vue === 'soiree' ? soiree : matchs;
  return (
    <View style={styles.page}>
      {liste.length ? (
        <FlashList
          key={vue}
          data={liste}
          extraData={maintenant}
          keyExtractor={({ chaine, programme }) => `${chaine.id}@${programme.debut}`}
          renderItem={({ item }) => <Diffusion {...item} image={vue === 'soiree' ? imageDe(catalogue, item.programme.titre) : undefined} maintenant={maintenant} />}
          contentInsetAdjustmentBehavior="never"
          contentContainerStyle={{ paddingTop: top + 124, paddingBottom: bottom + 24 }}
          scrollIndicatorInsets={{ top: 124 }}
        />
      ) : vue === 'soiree' ? (
        <Attente titre="Rien d’annoncé pour ce soir" detail="Ton fournisseur ne donne pas le guide de ces chaînes, ou la soirée est finie." />
      ) : (
        <Attente titre="Aucun match trouvé" detail="Les matchs sont reconnus dans le guide des chaînes de sport de ton fournisseur." />
      )}
      <View style={[styles.haut, { paddingTop: top }]}>
        <View style={styles.tete}>
          <BoutonVerre icone="left" nom="Retour" trait={2.4} onPress={aller.retour} />
          <Texte taille={28} ligne={34} gras={700} serre={-0.6} accessibilityRole="header">
            Ce soir
          </Texte>
        </View>
        <Segments
          choix={[
            { cle: 'soiree', nom: 'Programmes' },
            { cle: 'matchs', nom: 'Matchs du jour' },
          ]}
          actif={vue}
          onChoisir={setVue}
        />
      </View>
    </View>
  );
}

function Diffusion({ chaine, programme: p, image, maintenant }: Diffuse<Chaine> & { image?: string; maintenant: number }) {
  const enCours = p.debut <= maintenant;
  const moment = enCours ? quand(p.debut, p.fin, maintenant) : `${heure(p.debut)} à ${heure(p.fin)}`;
  return (
    <View style={styles.rang}>
      <Pressable accessibilityRole="button" accessibilityLabel={`${p.titre}, ${chaine.nom}, ${moment}`} onPress={() => aller.chaine(chaine.id)} style={styles.lien}>
        <View style={styles.vignette}>{image ? <Image source={aLaTaille(image, 'vignette')} recyclingKey={image} contentFit="cover" contentPosition={{ top: '28%', left: '50%' }} transition={160} style={StyleSheet.absoluteFill} /> : <Logo chaine={chaine} largeur={84} hauteur={42} taille={15} />}</View>
        <View style={styles.textes}>
          <Texte ligne={22} gras={600} numberOfLines={2}>
            {p.titre}
          </Texte>
          <Texte taille={15} ligne={20} couleur={couleurs.secondaire} uneLigne>
            {moment}
          </Texte>
          <Texte taille={15} ligne={20} couleur={couleurs.secondaire} uneLigne>
            {chaine.nom}
          </Texte>
        </View>
      </Pressable>
      {enCours ? (
        <View style={styles.lire}>
          <Icone nom="play" taille={17} />
        </View>
      ) : (
        <Rappel chaine={chaine} programme={p} />
      )}
    </View>
  );
}

const styles = StyleSheet.create({
  page: { flex: 1, backgroundColor: couleurs.fond },
  haut: { position: 'absolute', top: 0, left: 0, right: 0, paddingHorizontal: MARGE, paddingBottom: 12, gap: 14, backgroundColor: couleurs.fond },
  tete: { height: 46, flexDirection: 'row', alignItems: 'center', gap: 14 },
  rang: { minHeight: 88, paddingLeft: MARGE, paddingRight: 16, flexDirection: 'row', alignItems: 'center', gap: 8 },
  lien: { flex: 1, minHeight: 88, flexDirection: 'row', alignItems: 'center', gap: 14 },
  vignette: { width: 112, height: 68, borderRadius: 10, overflow: 'hidden', backgroundColor: 'rgba(255,255,255,.12)', alignItems: 'center', justifyContent: 'center' },
  textes: { flex: 1 },
  lire: { width: 48, height: 48, alignItems: 'center', justifyContent: 'center' },
});
