import { FlashList } from '@shopify/flash-list';
import { useFocusEffect } from 'expo-router';
import { useCallback, useDeferredValue, useMemo, useRef, useState } from 'react';
import { Pressable, StyleSheet, useWindowDimensions, View, type TextInputInstance } from 'react-native';
import { Affiche } from '@/composants/Affiche';
import { Appui } from '@/composants/Appui';
import { Attente } from '@/composants/Attente';
import { Logo, Tuile } from '@/composants/Cartes';
import { ChampRecherche } from '@/composants/Champ';
import { Icone } from '@/composants/Icone';
import { useMarges } from '@/composants/marges';
import { useBas } from '@/composants/useBas';
import { Puces } from '@/composants/Puces';
import { Rappel } from '@/composants/Rappel';
import { Titre } from '@/composants/Rangee';
import { Texte } from '@/composants/Texte';
import type { Categorie, Chaine, Film, Serie } from '@/domaine/catalogue';
import { illustrer } from '@/domaine/choix';
import { chercher, chercherProgrammes, type ProgrammeTrouve } from '@/domaine/recherche';
import { heure, nombre, quand } from '@/domaine/temps';
import { aller } from '@/ecrans/aller';
import { categoriesDe, useCatalogue } from '@/etat/catalogue';
import { basculerFavorite, useFavorite } from '@/etat/favoris';
import { programmeA, useGuide, useMaintenant, useProgrammes } from '@/etat/guide';
import { usePreferences } from '@/etat/preferences';
import { couleurs, MARGE } from '@/theme';

type Portee = 'tout' | 'chaines' | 'films' | 'series' | 'guide';
const PORTEES: { cle: Portee; nom: string }[] = [
  { cle: 'tout', nom: 'Tout' },
  { cle: 'chaines', nom: 'Chaînes' },
  { cle: 'films', nom: 'Films' },
  { cle: 'series', nom: 'Séries' },
  { cle: 'guide', nom: 'Guide TV' },
];
/** Nombre de résultats de chaque genre quand on cherche partout. */
const APERCU = { chaines: 4, films: 9, series: 6, guide: 6 };
const ECART = 11;

type Rang =
  | { type: 'titre'; cle: string; nom: string; portee?: Portee }
  | { type: 'chaine'; cle: string; chaine: Chaine }
  | { type: 'affiches'; cle: string; genre: 'film' | 'serie'; oeuvres: (Film | Serie)[] }
  | { type: 'programme'; cle: string; trouve: ProgrammeTrouve<Chaine> }
  | { type: 'recente'; cle: string; texte: string }
  | { type: 'tuiles'; cle: string; tuiles: { k: Categorie; image?: string }[] };

export default function Recherche() {
  const { top } = useMarges();
  const bas = useBas();
  const catalogue = useCatalogue();
  const guide = useGuide();
  const maintenant = useMaintenant();
  const recentes = usePreferences((e) => e.recherches);
  const retenir = usePreferences((e) => e.retenirRecherche);
  const [q, setQ] = useState('');
  const [portee, setPortee] = useState<Portee>('tout');
  const champ = useRef<TextInputInstance>(null);
  const saisie = useRef('');

  const taper = (texte: string) => {
    saisie.current = texte;
    setQ(texte);
    if (!texte) setPortee('tout');
  };
  // Ouvrir la recherche, c’est vouloir écrire ; mais pas au retour d’une fiche.
  useFocusEffect(
    useCallback(() => {
      const attente = setTimeout(() => {
        if (!saisie.current) champ.current?.focus();
      }, 120);
      return () => clearTimeout(attente);
    }, []),
  );

  // Les lettres s’écrivent tout de suite, les résultats suivent.
  const requete = useDeferredValue(q);
  const trouves = useMemo(() => chercher(catalogue, requete), [catalogue, requete]);
  const programmes = useMemo(() => chercherProgrammes(guide, catalogue.chaines, requete, maintenant), [guide, catalogue, requete, maintenant]);
  const parcours = useMemo(() => {
    const films = categoriesDe(catalogue, 'films').slice(0, 10);
    const images = illustrer(films, catalogue.films);
    return films.map((k) => ({ k, image: images[k.id] }));
  }, [catalogue]);

  const vide = !requete.trim();
  const nombres: Record<Portee, number> = { tout: 0, chaines: trouves.chaines.length, films: trouves.films.length, series: trouves.series.length, guide: programmes.length };
  const rangs: Rang[] = [];
  if (vide) {
    if (recentes.length) rangs.push({ type: 'titre', cle: 't-recentes', nom: 'Recherches récentes' }, ...recentes.slice(0, 5).map((texte): Rang => ({ type: 'recente', cle: `r-${texte}`, texte })));
    if (parcours.length) rangs.push({ type: 'titre', cle: 't-parcourir', nom: 'Parcourir' });
    for (let i = 0; i < parcours.length; i += 2) rangs.push({ type: 'tuiles', cle: `p-${i}`, tuiles: parcours.slice(i, i + 2) });
  } else {
    const section = (p: Exclude<Portee, 'tout'>, nom: string, remplir: (combien: number) => Rang[]) => {
      if (!nombres[p] || (portee !== 'tout' && portee !== p)) return;
      const combien = portee === 'tout' ? APERCU[p] : Infinity;
      rangs.push({ type: 'titre', cle: `t-${p}`, nom, portee: nombres[p] > combien ? p : undefined }, ...remplir(combien));
    };
    const affiches = (genre: 'film' | 'serie', liste: (Film | Serie)[]) => (combien: number) => {
      const r: Rang[] = [];
      const montres = liste.slice(0, combien);
      for (let i = 0; i < montres.length; i += 3) r.push({ type: 'affiches', cle: `${genre}-${montres[i]?.id}`, genre, oeuvres: montres.slice(i, i + 3) });
      return r;
    };
    section('chaines', 'Chaînes', (n) => trouves.chaines.slice(0, n).map((chaine) => ({ type: 'chaine', cle: `c-${chaine.id}`, chaine })));
    section('films', 'Films', affiches('film', trouves.films));
    section('series', 'Séries', affiches('serie', trouves.series));
    section('guide', 'À la télé', (n) => programmes.slice(0, n).map((trouve) => ({ type: 'programme', cle: `g-${trouve.chaine.id}-${trouve.programme.debut}`, trouve })));
  }

  const ouvrir = (faire: () => void) => () => {
    if (q.trim().length > 1) retenir(q.trim());
    faire();
  };
  const rendre = ({ item: r }: { item: Rang }) => {
    switch (r.type) {
      case 'titre':
        return (
          <View style={styles.section}>
            <Titre titre={r.nom} onPress={r.portee ? () => setPortee(r.portee ?? 'tout') : undefined} />
          </View>
        );
      case 'recente':
        return (
          <Pressable accessibilityRole="button" onPress={() => taper(r.texte)} style={styles.recente}>
            <Icone nom="clock" taille={20} couleur="rgba(255,255,255,.66)" />
            <Texte uneLigne>{r.texte}</Texte>
          </Pressable>
        );
      case 'tuiles':
        return (
          <View style={styles.tuiles}>
            {r.tuiles.map(({ k, image }) => (
              <Tuile key={k.id} nom={k.nom} image={image} hauteur={96} onPress={() => aller.categorie('films', k.id)} />
            ))}
            {r.tuiles.length < 2 && <View style={styles.souple} />}
          </View>
        );
      case 'chaine':
        return <LigneChaine chaine={r.chaine} onPress={ouvrir(() => aller.chaine(r.chaine.id))} />;
      case 'affiches':
        return <Trio rang={r} ouvrir={ouvrir} />;
      case 'programme':
        return <LigneProgramme trouve={r.trouve} maintenant={maintenant} onPress={ouvrir(() => aller.chaine(r.trouve.chaine.id))} />;
    }
  };

  const rien = !vide && !rangs.length;
  return (
    <View style={styles.page}>
      {rien ? (
        <Attente titre={`Rien pour « ${requete.trim()} »`} detail={portee === 'guide' ? 'Le guide se remplit avec les chaînes que tu regardes.' : 'Un seul mot du titre suffit, avec ou sans accents.'} />
      ) : (
        <FlashList
          data={rangs}
          keyExtractor={(r) => r.cle}
          getItemType={(r) => r.type}
          renderItem={rendre}
          keyboardShouldPersistTaps="handled"
          keyboardDismissMode="on-drag"
          contentInsetAdjustmentBehavior="never"
          contentContainerStyle={{ paddingTop: top + 104, paddingBottom: bas }}
          scrollIndicatorInsets={{ top: 104 }}
        />
      )}
      <View style={[styles.haut, { paddingTop: top }]}>
        <View style={styles.champ}>
          <ChampRecherche ref={champ} valeur={q} onChanger={taper} onSubmitEditing={() => q.trim().length > 1 && retenir(q.trim())} placeholder="Film, série, chaîne ou programme" accessibilityLabel="Rechercher" />
        </View>
        <View style={styles.puces}>
          <Puces puces={PORTEES.map((p) => ({ cle: p.cle, nom: p.nom, nombre: vide || p.cle === 'tout' ? '' : nombres[p.cle] >= 300 ? `${nombre(nombres[p.cle])}+` : nombre(nombres[p.cle]), active: p.cle === portee, onPress: () => setPortee(p.cle) }))} />
        </View>
      </View>
    </View>
  );
}

function Trio({ rang, ouvrir }: { rang: Extract<Rang, { type: 'affiches' }>; ouvrir: (faire: () => void) => () => void }) {
  const { width } = useWindowDimensions();
  const largeur = (width - 2 * MARGE - 2 * ECART) / 3;
  return (
    <View style={styles.trio}>
      {rang.oeuvres.map((x) => (
        <Affiche key={x.id} titre={x.titre} annee={x.annee} image={x.affiche} largeur={largeur} onPress={ouvrir(() => (rang.genre === 'film' ? aller.film(x.id) : aller.serie(x.id)))} />
      ))}
    </View>
  );
}

function LigneChaine({ chaine, onPress }: { chaine: Chaine; onPress: () => void }) {
  const favorite = useFavorite(chaine.id);
  const maintenant = useMaintenant();
  const p = programmeA(useProgrammes(chaine), maintenant);
  return (
    <View style={styles.rangChaine}>
      <Appui nom={p ? `${chaine.nom} : ${p.titre}` : chaine.nom} onPress={onPress} style={styles.chaine}>
        <View style={styles.logo}>
          <Logo chaine={chaine} largeur={74} hauteur={40} />
        </View>
        <View style={styles.souple}>
          <Texte ligne={22} gras={600} uneLigne>
            {chaine.nom}
          </Texte>
          <Texte taille={15} ligne={20} couleur={couleurs.secondaire} uneLigne>
            {p ? `${p.titre}, jusqu’à ${heure(p.fin)}` : 'En direct'}
          </Texte>
        </View>
      </Appui>
      <Pressable accessibilityRole="button" accessibilityLabel={`Chaîne favorite, ${chaine.nom}`} accessibilityState={{ selected: favorite }} onPress={() => basculerFavorite(chaine)} style={styles.etoile}>
        <Icone nom="star" taille={24} plein={favorite} couleur={favorite ? couleurs.etoile : couleurs.blanc} />
      </Pressable>
    </View>
  );
}

function LigneProgramme({ trouve: { chaine, programme: p }, maintenant, onPress }: { trouve: ProgrammeTrouve<Chaine>; maintenant: number; onPress: () => void }) {
  const enCours = p.debut <= maintenant;
  return (
    <View style={styles.programme}>
      <Pressable accessibilityRole="button" accessibilityLabel={`${p.titre}, ${chaine.nom}, ${quand(p.debut, p.fin, maintenant)}`} disabled={!enCours} onPress={onPress} style={styles.lien}>
        <View style={styles.petitLogo}>
          <Logo chaine={chaine} largeur={58} hauteur={30} taille={13} />
        </View>
        <View style={styles.souple}>
          <Texte ligne={22} gras={600} uneLigne>
            {p.titre}
          </Texte>
          <Texte taille={15} ligne={19} couleur={couleurs.secondaire} uneLigne>
            {quand(p.debut, p.fin, maintenant)}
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
  haut: { position: 'absolute', top: 0, left: 0, right: 0, backgroundColor: couleurs.fond, paddingBottom: 6 },
  champ: { marginHorizontal: MARGE },
  puces: { marginTop: 6 },
  section: { paddingTop: 16 },
  recente: { marginHorizontal: MARGE, height: 50, flexDirection: 'row', alignItems: 'center', gap: 12 },
  tuiles: { marginHorizontal: MARGE, marginBottom: 12, flexDirection: 'row', gap: 12 },
  souple: { flex: 1 },
  rangChaine: { marginLeft: MARGE, marginRight: 14, height: 68, flexDirection: 'row', alignItems: 'center' },
  etoile: { width: 48, height: 48, alignItems: 'center', justifyContent: 'center' },
  chaine: { flex: 1, height: 68, flexDirection: 'row', alignItems: 'center', gap: 14 },
  logo: { width: 94, height: 56, borderRadius: 10, backgroundColor: 'rgba(255,255,255,.12)', alignItems: 'center', justifyContent: 'center' },
  lire: { width: 40, height: 40, borderRadius: 20, backgroundColor: couleurs.surface, alignItems: 'center', justifyContent: 'center' },
  trio: { marginHorizontal: MARGE, marginBottom: ECART, flexDirection: 'row', gap: ECART },
  programme: { marginLeft: MARGE, marginRight: 16, height: 62, flexDirection: 'row', alignItems: 'center', gap: 8 },
  lien: { flex: 1, height: 62, flexDirection: 'row', alignItems: 'center', gap: 14 },
  petitLogo: { width: 72, height: 44, borderRadius: 9, backgroundColor: 'rgba(255,255,255,.1)', alignItems: 'center', justifyContent: 'center' },
});
