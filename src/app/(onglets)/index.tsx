import { LinearGradient } from 'expo-linear-gradient';
import { router } from 'expo-router';
import { useMemo, useState } from 'react';
import { Alert, StyleSheet, View } from 'react-native';
import Animated, { useAnimatedScrollHandler, useAnimatedStyle, useSharedValue, withTiming } from 'react-native-reanimated';
import { Affiche } from '@/composants/Affiche';
import { Attente } from '@/composants/Attente';
import { BoutonDiffusion } from '@/composants/BoutonDiffusion';
import { CarteChaine, CarteReprise, Tuile } from '@/composants/Cartes';
import { EnTete } from '@/composants/EnTete';
import { useBas } from '@/composants/useBas';
import { BoutonSource, MenuSources } from '@/composants/MenuSources';
import { Rangee } from '@/composants/Rangee';
import { useCouleur } from '@/composants/useCouleur';
import { BoutonVerre } from '@/composants/Verre';
import { Vitrine } from '@/composants/Vitrine';
import type { Catalogue, Film, Serie } from '@/domaine/catalogue';
import { aLaUne, illustrer, trier } from '@/domaine/choix';
import { aReprendre, type Avancement } from '@/domaine/reprise';
import { nombre } from '@/domaine/temps';
import { aller } from '@/ecrans/aller';
import { Chargement } from '@/ecrans/Chargement';
import { categoriesDe, indexer, useCatalogue } from '@/etat/catalogue';
import { usePreferences } from '@/etat/preferences';

type Carte = { cle: string; genre: 'film' | 'serie'; oeuvre: Film | Serie };
const LARGEUR = 124;

export default function Accueil() {
  const catalogue = useCatalogue();
  const { films, series } = indexer(catalogue);
  const { avancements, maListe, chainesFavorites, derniereChaine, epinglees, oublierReprise } = usePreferences();
  const [rang, setRang] = useState(0);
  const [menu, setMenu] = useState(false);
  const bas = useBas();
  const defilement = useSharedValue(0);
  const defiler = useAnimatedScrollHandler((e) => {
    defilement.set(e.contentOffset.y);
  });

  const une = useMemo(() => aLaUne(catalogue.films, catalogue.series, new Date().getFullYear()), [catalogue]);
  const place = une.length ? rang % une.length : 0;
  const couleur = useCouleur(une[place]?.oeuvre.affiche);

  const reprises = aReprendre(avancements).filter((a) => (a.genre === 'film' ? films : series).has(a.id));
  const liste = maListe.flatMap((cle): Carte[] => {
    const [genre, id] = [cle.slice(0, cle.indexOf(':')), cle.slice(cle.indexOf(':') + 1)];
    const oeuvre = genre === 'film' ? films.get(id) : series.get(id);
    return oeuvre ? [{ cle, genre: genre as Carte['genre'], oeuvre }] : [];
  });
  const nouveaux = (l: (Film | Serie)[], genre: Carte['genre']) => trier(l, 'ajout').slice(0, 24).map((oeuvre): Carte => ({ cle: oeuvre.id, genre, oeuvre }));
  const directs = useMemo(() => chainesAccueil(catalogue, derniereChaine ? [...chainesFavorites, derniereChaine] : chainesFavorites), [catalogue, chainesFavorites, derniereChaine]);
  const categories = useMemo(() => {
    const possibles = categoriesDe(catalogue, 'films');
    const choisies = possibles.filter((k) => epinglees?.includes(k.id));
    return (choisies.length ? choisies : possibles).slice(0, 8);
  }, [catalogue, epinglees]);
  const images = useMemo(() => illustrer(categories, catalogue.films), [categories, catalogue]);

  const carte = (c: Carte) => <Affiche titre={c.oeuvre.titre} annee={c.oeuvre.annee} image={c.oeuvre.affiche} largeur={LARGEUR} onPress={() => (c.genre === 'film' ? aller.film(c.oeuvre.id) : aller.serie(c.oeuvre.id))} />;
  const oublier = (r: Avancement) =>
    Alert.alert(r.titre, undefined, [
      { text: 'Voir la fiche', onPress: () => (r.genre === 'film' ? aller.film(r.id) : aller.serie(r.id)) },
      { text: 'Retirer de la reprise', style: 'destructive', onPress: () => oublierReprise(r.genre, r.id) },
      { text: 'Annuler', style: 'cancel' },
    ]);

  const vide = !catalogue.chaines.length && !catalogue.films.length && !catalogue.series.length;
  return (
    <View style={styles.page}>
      <Fond couleur={couleur} />
      {vide ? (
        <Chargement repli={<Attente titre="Rien à afficher" detail="Aucune chaîne, aucun film ni aucune série dans les langues choisies." action={{ nom: 'Choisir les langues', onPress: () => router.push('/sources') }} />} />
      ) : (
        <Animated.ScrollView onScroll={defiler} scrollEventThrottle={16} showsVerticalScrollIndicator={false} contentInsetAdjustmentBehavior="never" contentContainerStyle={{ paddingBottom: bas }}>
          {une.length > 0 ? <Vitrine une={une} rang={place} onRang={setRang} /> : <View style={styles.sansVitrine} />}
          <Rangee
            titre="Reprendre"
            haut={4}
            donnees={reprises.slice(0, 20)}
            cle={(r) => `${r.genre}:${r.id}`}
            rendre={(r) => <CarteReprise reprise={r} image={r.image ?? (r.genre === 'film' ? films : series).get(r.id)?.affiche} onPress={() => (r.genre === 'film' ? aller.lireFilm(r.id) : aller.lireEpisode(r.id, r.saison ?? 1, r.numero ?? 1))} onLongPress={() => oublier(r)} />}
          />
          <Rangee titre="En direct maintenant" onTitre={() => router.navigate('/direct')} donnees={directs} cle={(c) => c.id} rendre={(c) => <CarteChaine chaine={c} onPress={() => aller.chaine(c.id)} />} />
          <Rangee titre="Ma liste" haut={34} donnees={liste} cle={(c) => c.cle} rendre={carte} />
          <Rangee titre="Nouveaux films" haut={36} onTitre={() => router.navigate('/films')} donnees={nouveaux(catalogue.films, 'film')} cle={(c) => c.cle} rendre={carte} />
          <Rangee titre="Nouvelles séries" haut={36} onTitre={() => router.navigate('/series')} donnees={nouveaux(catalogue.series, 'serie')} cle={(c) => c.cle} rendre={carte} />
          <Rangee
            titre="Mes catégories"
            haut={36}
            onTitre={() => aller.categories('films')}
            donnees={categories}
            cle={(k) => k.id}
            rendre={(k) => <Tuile nom={k.nom} image={images[k.id]} largeur={168} onPress={() => aller.categorie('films', k.id)} />}
            fin={<Tuile nom="Toutes" detail={`${nombre(catalogue.categories.length)} catégories`} largeur={168} onPress={() => aller.categories('films')} />}
          />
        </Animated.ScrollView>
      )}
      <EnTete defilement={defilement} de={420}>
        <BoutonSource ouvert={menu} onOuvrir={() => setMenu(true)} />
        <BoutonDiffusion />
        <BoutonVerre icone="gear" nom="Réglages" tailleIcone={23} trait={1.7} onPress={aller.sources} />
      </EnTete>
      {menu && <MenuSources onFermer={() => setMenu(false)} />}
    </View>
  );
}

/** Les chaînes choisies d’abord, puis les premières du fournisseur. */
function chainesAccueil(catalogue: Catalogue, choisies: string[]) {
  const { chaines } = indexer(catalogue);
  return [...new Set([...choisies.flatMap((id) => chaines.get(id) ?? []), ...catalogue.chaines.filter((c) => c.logo).slice(0, 12)])].slice(0, 14);
}

/** Fond qui passe doucement d’une couleur à l’autre quand on change de titre. */
function Fond({ couleur }: { couleur: string }) {
  const style = useAnimatedStyle(() => ({ backgroundColor: withTiming(couleur, { duration: 600 }) }), [couleur]);
  return (
    <Animated.View style={[StyleSheet.absoluteFill, style]}>
      <LinearGradient colors={['rgba(12,13,16,0)', 'rgba(12,13,16,.52)']} locations={[0.24, 1]} style={StyleSheet.absoluteFill} />
    </Animated.View>
  );
}

const styles = StyleSheet.create({
  page: { flex: 1 },
  sansVitrine: { height: 132 },
});
