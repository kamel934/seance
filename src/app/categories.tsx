import { useLocalSearchParams } from 'expo-router';
import { useMemo, useState } from 'react';
import { FlatList, Pressable, StyleSheet, View } from 'react-native';
import { ChampRecherche } from '@/composants/Champ';
import { Tuile } from '@/composants/Cartes';
import { Icone } from '@/composants/Icone';
import { useMarges } from '@/composants/marges';
import { Titre } from '@/composants/Rangee';
import { Segments } from '@/composants/Segments';
import { Texte } from '@/composants/Texte';
import { BoutonVerre } from '@/composants/Verre';
import type { Categorie, Genre } from '@/domaine/catalogue';
import { illustrer } from '@/domaine/choix';
import { nombre } from '@/domaine/temps';
import { plat } from '@/domaine/titres';
import { aller } from '@/ecrans/aller';
import { categoriesDe, useCatalogue } from '@/etat/catalogue';
import { usePreferences } from '@/etat/preferences';
import { couleurs, MARGE } from '@/theme';

const GENRES: { cle: Genre; nom: string }[] = [
  { cle: 'direct', nom: 'Direct' },
  { cle: 'films', nom: 'Films' },
  { cle: 'series', nom: 'Séries' },
];
const MOTS: Record<Genre, string> = { direct: 'chaîne', films: 'film', series: 'série' };

/** Toutes les catégories d’un genre : épinglées en images, puis de A à Z. */
export default function Categories() {
  const params = useLocalSearchParams<{ genre?: Genre }>();
  const { top, bottom } = useMarges();
  const catalogue = useCatalogue();
  const [genre, setGenre] = useState<Genre>(params.genre ?? 'films');
  const [q, setQ] = useState('');
  const epinglees = usePreferences((e) => e.epinglees);

  const toutes = useMemo(() => categoriesDe(catalogue, genre).map((k) => ({ k, cle: plat(k.nom) })).sort((a, b) => (a.cle < b.cle ? -1 : 1)), [catalogue, genre]);
  const cherche = plat(q);
  const visibles = cherche ? toutes.filter((x) => x.cle.includes(cherche)) : toutes;
  const mises = toutes.filter((x) => epinglees?.includes(x.k.id)).map((x) => x.k);
  const images = useMemo(() => illustrer(mises, genre === 'films' ? catalogue.films : genre === 'series' ? catalogue.series : []), [mises, genre, catalogue]);
  const compter = (k: Categorie) => `${nombre(k.nombre)} ${MOTS[genre]}${k.nombre > 1 ? 's' : ''}`;

  return (
    <View style={styles.page}>
      <FlatList
        data={visibles}
        keyExtractor={(x) => x.k.id}
        initialNumToRender={14}
        keyboardShouldPersistTaps="handled"
        keyboardDismissMode="on-drag"
        contentInsetAdjustmentBehavior="never"
        contentContainerStyle={{ paddingTop: top + 116, paddingBottom: bottom + 24 }}
        scrollIndicatorInsets={{ top: 116 }}
        renderItem={({ item: { k } }) => <LigneCategorie categorie={k} genre={genre} epinglee={!!epinglees?.includes(k.id)} />}
        ListHeaderComponent={
          <>
            <View style={styles.champ}>
              <ChampRecherche valeur={q} onChanger={setQ} hauteur={46} placeholder={`Chercher parmi ${nombre(toutes.length)} catégories`} accessibilityLabel="Chercher une catégorie" />
            </View>
            {!cherche && mises.length > 0 && (
              <>
                <Titre titre="Épinglées" />
                <View style={styles.tuiles}>
                  {mises.map((k) => (
                    <View key={k.id} style={styles.tuile}>
                      <Tuile nom={k.nom} detail={compter(k)} image={images[k.id]} hauteur={104} onPress={() => aller.categorie(genre, k.id)} />
                    </View>
                  ))}
                </View>
              </>
            )}
            <Titre titre="De A à Z" />
          </>
        }
        ListEmptyComponent={
          <Texte taille={16} ligne={23} couleur={couleurs.secondaire} style={styles.rien}>
            {cherche ? `Aucune catégorie avec « ${q.trim()} ».` : 'Aucune catégorie.'}
          </Texte>
        }
      />
      <View style={[styles.haut, { paddingTop: top }]}>
        <View style={styles.barre}>
          <BoutonVerre icone="left" nom="Retour" trait={2.4} onPress={aller.retour} />
          <Texte taille={28} ligne={34} gras={700} serre={-0.6} accessibilityRole="header">
            Catégories
          </Texte>
        </View>
        <Segments
          choix={GENRES}
          actif={genre}
          onChoisir={(g) => {
            setGenre(g);
            setQ('');
          }}
        />
      </View>
    </View>
  );
}

function epingler(id: string) {
  usePreferences.setState(({ epinglees }) => ({ epinglees: epinglees?.includes(id) ? epinglees.filter((x) => x !== id) : [...(epinglees ?? []), id] }));
}

function LigneCategorie({ categorie: k, genre, epinglee }: { categorie: Categorie; genre: Genre; epinglee: boolean }) {
  return (
    <View style={styles.ligne}>
      <Pressable accessibilityRole="button" accessibilityLabel={`${k.nom}, ${nombre(k.nombre)}`} onPress={() => aller.categorie(genre, k.id)} style={styles.lien}>
        <View style={styles.textes}>
          <Texte ligne={22} gras={500} uneLigne>
            {k.nom}
          </Texte>
          {k.reunies > 1 && (
            <Texte taille={14} ligne={18} couleur="rgba(255,255,255,.68)">
              {k.reunies} listes réunies
            </Texte>
          )}
        </View>
        <Texte taille={16} couleur={couleurs.secondaire}>
          {nombre(k.nombre)}
        </Texte>
      </Pressable>
      <Pressable accessibilityRole="button" accessibilityLabel={`Épingler ${k.nom}`} accessibilityState={{ selected: epinglee }} onPress={() => epingler(k.id)} style={styles.epingle}>
        <Icone nom="pin" taille={21} plein={epinglee} couleur={epinglee ? couleurs.blanc : couleurs.discret} />
      </Pressable>
    </View>
  );
}

const styles = StyleSheet.create({
  page: { flex: 1, backgroundColor: couleurs.fond },
  champ: { marginHorizontal: MARGE, marginBottom: 20 },
  tuiles: { flexDirection: 'row', flexWrap: 'wrap', paddingHorizontal: MARGE - 6, paddingBottom: 14 },
  tuile: { width: '50%', height: 116, paddingHorizontal: 6, paddingBottom: 12 },
  rien: { marginHorizontal: MARGE, marginTop: 6 },
  haut: { position: 'absolute', top: 0, left: 0, right: 0, paddingHorizontal: MARGE, paddingBottom: 12, backgroundColor: couleurs.fond },
  barre: { height: 46, marginBottom: 12, flexDirection: 'row', alignItems: 'center', gap: 14 },
  ligne: { marginLeft: MARGE, paddingRight: 10, height: 60, flexDirection: 'row', alignItems: 'center', borderBottomWidth: 1, borderBottomColor: couleurs.filet },
  lien: { flex: 1, height: 60, flexDirection: 'row', alignItems: 'center', gap: 12 },
  textes: { flex: 1 },
  epingle: { width: 48, height: 48, alignItems: 'center', justifyContent: 'center' },
});
