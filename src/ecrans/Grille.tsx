import { FlashList } from '@shopify/flash-list';
import { useDeferredValue, useMemo, useRef, useState } from 'react';
import { Pressable, StyleSheet, useWindowDimensions, View, type HostInstance } from 'react-native';
import { useSharedValue } from 'react-native-reanimated';
import { Affiche } from '@/composants/Affiche';
import { Attente } from '@/composants/Attente';
import { BoutonDiffusion } from '@/composants/BoutonDiffusion';
import { EnTete } from '@/composants/EnTete';
import { Icone } from '@/composants/Icone';
import { useMarges } from '@/composants/marges';
import { useBas } from '@/composants/useBas';
import { Menu } from '@/composants/Menu';
import { Puces, type Puce } from '@/composants/Puces';
import { Texte } from '@/composants/Texte';
import type { Film, Serie } from '@/domaine/catalogue';
import { trier, type Tri } from '@/domaine/choix';
import { progression, type Avancements } from '@/domaine/reprise';
import { nombre } from '@/domaine/temps';
import { categoriesDe, useCatalogue } from '@/etat/catalogue';
import { usePreferences } from '@/etat/preferences';
import { MARGE } from '@/theme';
import { aller } from './aller';
import { Chargement } from './Chargement';

const TRIS: Record<Tri, string> = { ajout: 'Ajout récent', nom: 'De A à Z', annee: 'Année', note: 'Les mieux notés' };
const ECART = 11;
const COLONNES = 3;

interface Props {
  genre: 'films' | 'series';
  /** Catégorie choisie ; vide : toutes. */
  categorie?: string;
  onCategorie: (id: string | undefined) => void;
}

/** Films ou séries, en affiches, par catégorie. */
export function Grille({ genre, categorie, onCategorie }: Props) {
  const catalogue = useCatalogue();
  const { top } = useMarges();
  const bas = useBas();
  const { width } = useWindowDimensions();
  const tri = usePreferences((e) => e.tri);
  const epinglees = usePreferences((e) => e.epinglees);
  const avancements = usePreferences((e) => e.avancements);
  const [menu, setMenu] = useState<number>();
  const defilement = useSharedValue(0);
  const bouton = useRef<HostInstance>(null);

  const films = genre === 'films';
  const nom = films ? 'film' : 'série';
  const tout: (Film | Serie)[] = films ? catalogue.films : catalogue.series;
  const categories = categoriesDe(catalogue, genre);
  const active = categories.find((k) => k.id === categorie);

  // Trier des milliers de titres prend un instant : les puces réagissent d’abord, la grille suit.
  const vueCategorie = useDeferredValue(active?.id);
  const vueTri = useDeferredValue(tri);
  const titres = useMemo(() => {
    const triee = trier(tout, vueTri);
    return vueCategorie ? triee.filter((x) => x.categories.includes(vueCategorie)) : triee;
  }, [tout, vueCategorie, vueTri]);

  const mises = [...categories.filter((k) => epinglees?.includes(k.id)), ...categories.filter((k) => !epinglees?.includes(k.id))].slice(0, 12);
  const visibles = active && !mises.includes(active) ? [active, ...mises] : mises;
  const puces: Puce[] = [
    { cle: 'categories', nom: 'Catégories', icone: 'list', onPress: () => aller.categories(genre) },
    { cle: 'toutes', nom: films ? 'Tous' : 'Toutes', active: !active, onPress: () => onCategorie(undefined) },
    ...visibles.map((k) => ({ cle: k.id, nom: k.nom, active: k === active, onPress: () => onCategorie(k.id) })),
  ];

  const largeur = (width - 2 * MARGE - (COLONNES - 1) * ECART) / COLONNES;
  const haut = top + 110;
  const entete = (
    <View style={styles.compte}>
      <Texte taille={16} couleur="rgba(255,255,255,.7)">
        {nombre(titres.length)} {nom}
        {titres.length > 1 ? 's' : ''}
      </Texte>
      <Pressable ref={bouton} accessibilityRole="button" accessibilityLabel={`Trier : ${TRIS[tri]}`} onPress={() => bouton.current?.measureInWindow((_x, y, _l, h) => setMenu(y + h))} style={styles.tri}>
        <Icone nom="sort" taille={19} trait={1.9} />
        <Texte taille={16} gras={500}>
          {TRIS[tri]}
        </Texte>
      </Pressable>
    </View>
  );

  return (
    <View style={styles.page}>
      {tout.length === 0 ? (
        <Chargement repli={<Attente titre={films ? 'Aucun film' : 'Aucune série'} detail={`Cette source ne propose pas de ${nom}s.`} />} />
      ) : (
        <FlashList
          key={`${categorie ?? ''}${tri}`}
          data={titres}
          extraData={avancements}
          numColumns={COLONNES}
          keyExtractor={(x) => x.id}
          renderItem={({ item }) => (
            <View style={styles.case}>
              <Affiche titre={item.titre} annee={item.annee} image={item.affiche} largeur={largeur} vu={films ? vu(avancements, item.id) : 0} onPress={() => (films ? aller.film(item.id) : aller.serie(item.id))} />
            </View>
          )}
          ListHeaderComponent={entete}
          contentContainerStyle={{ paddingTop: haut, paddingBottom: bas, paddingHorizontal: MARGE - ECART / 2 }}
          contentInsetAdjustmentBehavior="never"
          scrollIndicatorInsets={{ top: haut - top }}
          onScroll={(e) => {
            defilement.set(e.nativeEvent.contentOffset.y);
          }}
          scrollEventThrottle={16}
        />
      )}
      <EnTete defilement={defilement} hauteur={110}>
        <Texte taille={34} ligne={40} gras={700} serre={-0.9} accessibilityRole="header" style={styles.titre}>
          {films ? 'Films' : 'Séries'}
        </Texte>
        <BoutonDiffusion />
      </EnTete>
      <View style={[styles.puces, { top: top + 56 }]}>
        <Puces puces={puces} />
      </View>
      {menu !== undefined && (
        <Menu
          nom="Trier"
          choix={(Object.keys(TRIS) as Tri[]).map((t) => ({ cle: t, nom: TRIS[t], actif: t === tri, onPress: () => usePreferences.setState({ tri: t }) }))}
          position={{ right: MARGE, top: menu + 2, width: 224 }}
          onFermer={() => setMenu(undefined)}
        />
      )}
    </View>
  );
}

const vu = (avancements: Avancements, id: string) => {
  const a = avancements[`film:${id}`];
  return a && !a.vu ? progression(a) : 0;
};

const styles = StyleSheet.create({
  page: { flex: 1 },
  titre: { flex: 1 },
  puces: { position: 'absolute', left: 0, right: 0 },
  compte: { height: 44, marginBottom: 8, marginHorizontal: ECART / 2, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  tri: { height: 44, flexDirection: 'row', alignItems: 'center', gap: 7 },
  case: { alignItems: 'center', paddingBottom: ECART },
});
