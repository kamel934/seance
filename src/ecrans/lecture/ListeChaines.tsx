import { FlashList } from '@shopify/flash-list';
import { memo } from 'react';
import { Pressable, ScrollView, StyleSheet, View, type StyleProp, type ViewStyle } from 'react-native';
import { Barre } from '@/composants/Barre';
import { Logo } from '@/composants/Cartes';
import { Fondu } from '@/composants/Fondu';
import { Icone } from '@/composants/Icone';
import { Texte } from '@/composants/Texte';
import type { Chaine } from '@/domaine/catalogue';
import { useGroupe, useGroupes } from '@/etat/direct';
import { basculerFavorite, useFavorite } from '@/etat/favoris';
import { programmeA, useGuide, useGuideVisible, useMaintenant } from '@/etat/guide';
import { couleurs } from '@/theme';

const HAUTEUR = 62;
const ECART = 4;

interface Props {
  enCours?: string;
  /** Place laissée à l’îlot de l’iPhone couché. */
  gauche: number;
  onChaine: (c: Chaine) => void;
  /** On vient de toucher la liste. */
  onToucher: () => void;
  style?: StyleProp<ViewStyle>;
}

/** Les chaînes par-dessus la vidéo : le groupe en haut, puis une ligne par chaîne avec ce qui passe. */
export function ListeChaines({ enCours, gauche, onChaine, onToucher, style }: Props) {
  const { groupe, liste, choisir } = useGroupe();
  const groupes = useGroupes();
  const maintenant = useMaintenant();
  const voir = useGuideVisible('plein écran');
  return (
    <View onTouchStart={onToucher} style={style}>
      <Fondu versDroite de={0.88} a={1} style={styles.groupes}>
        <ScrollView horizontal showsHorizontalScrollIndicator={false} onScrollBeginDrag={onToucher} contentContainerStyle={[styles.ligne, { paddingLeft: gauche }]}>
          {groupes.map((g) => (
            <Pressable key={g.cle} accessibilityRole="button" accessibilityState={{ selected: g.cle === groupe }} onPress={() => choisir(g.cle)} style={styles.zone}>
              <View style={[styles.puce, g.cle === groupe && styles.puceActive]}>
                <Texte taille={16} gras={500} couleur={g.cle === groupe ? couleurs.fond : couleurs.blanc} maxFontSizeMultiplier={1.1}>
                  {g.nom}
                </Texte>
              </View>
            </Pressable>
          ))}
        </ScrollView>
      </Fondu>
      <View style={[styles.liste, { marginLeft: gauche - 8 }]}>
        {liste.length ? (
          <FlashList
            key={groupe}
            data={liste}
            extraData={[enCours, maintenant]}
            keyExtractor={(c) => c.id}
            initialScrollIndex={Math.max(0, liste.findIndex((c) => c.id === enCours))}
            renderItem={({ item }) => <Rang chaine={item} active={item.id === enCours} maintenant={maintenant} onChaine={onChaine} />}
            onViewableItemsChanged={voir}
            viewabilityConfig={{ itemVisiblePercentThreshold: 20, minimumViewTime: 200 }}
            onScrollBeginDrag={onToucher}
            contentInsetAdjustmentBehavior="never"
            showsVerticalScrollIndicator={false}
            contentContainerStyle={styles.contenu}
          />
        ) : (
          <Texte taille={16} ligne={22} couleur="rgba(255,255,255,.8)" style={styles.vide}>
            {groupe === 'favoris' ? 'Aucune chaîne favorite pour le moment.' : 'Aucune chaîne ici.'}
          </Texte>
        )}
      </View>
    </View>
  );
}

const Rang = memo(function Rang({ chaine, active, maintenant, onChaine }: { chaine: Chaine; active: boolean; maintenant: number; onChaine: (c: Chaine) => void }) {
  const p = programmeA(
    useGuide((e) => e[chaine.id]),
    maintenant,
  );
  const favorite = useFavorite(chaine.id);
  const couleur = active ? couleurs.fond : couleurs.blanc;
  return (
    <Pressable accessibilityRole="button" accessibilityState={{ selected: active }} accessibilityLabel={p ? `${chaine.nom}, ${p.titre}` : chaine.nom} accessibilityHint="Appui long : ajouter aux favoris ou en retirer" onPress={() => onChaine(chaine)} onLongPress={() => basculerFavorite(chaine)} style={[styles.rang, active && styles.active]}>
      <Texte taille={15} gras={500} couleur={active ? 'rgba(20,22,27,.78)' : 'rgba(255,255,255,.78)'} uneLigne maxFontSizeMultiplier={1} style={styles.numero}>
        {chaine.numero}
      </Texte>
      <View style={[styles.logo, active && styles.logoActif]}>
        <Logo chaine={chaine} largeur={60} hauteur={34} taille={12} />
      </View>
      <View style={styles.textes}>
        <Texte taille={16} ligne={21} gras={600} couleur={couleur} uneLigne maxFontSizeMultiplier={1.1}>
          {p?.titre ?? chaine.nom}
        </Texte>
        {p && <Barre part={(maintenant - p.debut) / (p.fin - p.debut)} fond={active ? 'rgba(20,22,27,.2)' : 'rgba(255,255,255,.26)'} couleur={couleur} />}
      </View>
      {favorite && <Icone nom="star" taille={16} plein couleur={active ? couleurs.fond : couleurs.etoile} />}
    </Pressable>
  );
});

const styles = StyleSheet.create({
  groupes: { height: 44 },
  ligne: { gap: 6, paddingRight: 40 },
  zone: { height: 44, justifyContent: 'center' },
  puce: { height: 34, borderRadius: 17, paddingHorizontal: 14, justifyContent: 'center', backgroundColor: 'rgba(255,255,255,.16)' },
  puceActive: { backgroundColor: couleurs.blanc },
  liste: { flex: 1, marginTop: 6 },
  contenu: { paddingBottom: 24 },
  vide: { marginTop: 14, marginLeft: 8 },
  rang: { height: HAUTEUR, marginBottom: ECART, borderRadius: 16, paddingLeft: 8, paddingRight: 14, flexDirection: 'row', alignItems: 'center', gap: 10 },
  active: { backgroundColor: couleurs.blanc },
  numero: { width: 30, textAlign: 'right', fontVariant: ['tabular-nums'] },
  logo: { width: 72, height: 46, borderRadius: 10, backgroundColor: 'rgba(255,255,255,.1)', alignItems: 'center', justifyContent: 'center', overflow: 'hidden' },
  logoActif: { backgroundColor: '#23262e' },
  textes: { flex: 1, gap: 6 },
});
