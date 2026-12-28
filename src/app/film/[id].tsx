import { useLocalSearchParams } from 'expo-router';
import * as WebBrowser from 'expo-web-browser';
import { useMemo, useState, type ReactNode } from 'react';
import { Pressable, StyleSheet, View } from 'react-native';
import { Acteurs } from '@/composants/Acteurs';
import { Affiche } from '@/composants/Affiche';
import { Appui } from '@/composants/Appui';
import { Barre } from '@/composants/Barre';
import { direEtat, iconeEtat, Progres } from '@/composants/BoutonTelechargement';
import { Icone, type NomIcone } from '@/composants/Icone';
import { Rangee } from '@/composants/Rangee';
import { Texte } from '@/composants/Texte';
import { Verre } from '@/composants/Verre';
import { decrireVersion, distinctes, etiquettes } from '@/domaine/catalogue';
import { proches } from '@/domaine/choix';
import { progression } from '@/domaine/reprise';
import { duree, reste } from '@/domaine/temps';
import { reunirSaga } from '@/domaine/tmdb';
import { aller } from '@/ecrans/aller';
import { ChoixVersion } from '@/ecrans/ChoixVersion';
import { Fiche } from '@/ecrans/Fiche';
import { Introuvable } from '@/ecrans/Introuvable';
import { useCatalogue, useIndex } from '@/etat/catalogue';
import { useFicheFilm } from '@/etat/fiches';
import { mediaFilm } from '@/etat/medias';
import { usePreferences } from '@/etat/preferences';
import { telecharger, useTelechargement } from '@/etat/telechargements';
import { useSaga } from '@/etat/tmdb';
import { useVersion } from '@/etat/versions';
import { couleurs, MARGE } from '@/theme';

export default function FicheFilm() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const catalogue = useCatalogue();
  const film = useIndex().films.get(id);
  const fiche = useFicheFilm(film);
  const [feuille, setFeuille] = useState(false);
  const cle = `film:${id}`;
  const dansListe = usePreferences((e) => e.maListe.includes(cle));
  const basculer = usePreferences((e) => e.basculerListe);
  const avancement = usePreferences((e) => e.avancements[cle]);
  const version = useVersion(cle, 'film', film?.versions ?? []);
  const autres = useMemo(() => (film ? proches(film, catalogue.films, catalogue.categories, fiche.genres) : undefined), [film, catalogue, fiche.genres]);

  const garde = useTelechargement(cle);
  const parts = useSaga(fiche.saga?.id);
  const saga = useMemo(() => reunirSaga(parts ?? [], catalogue.films), [parts, catalogue]);

  if (!film) return <Introuvable titre="Ce film n’est plus dans tes sources" detail="Le fournisseur l’a peut-être retiré ou renommé." />;

  const commence = avancement && !avancement.vu && avancement.position > 0 ? avancement : undefined;
  const { image, langue } = version ? decrireVersion(version) : { image: '', langue: '' };
  const categories = film.categories.flatMap((k) => catalogue.categories.find((c) => c.id === k)?.nom ?? []);
  const tableau: [string, string | undefined][] = [
    ['Genre', (fiche.genres ?? categories).join(', ')],
    ['Réalisation', fiche.realisation],
    ['Avec', fiche.acteurs?.length ? undefined : fiche.avec],
    ['Version', [image, langue.toLowerCase()].filter(Boolean).join(', ')],
  ];
  return (
    <>
      <Fiche titre={film.titre} annee={film.annee} affiche={fiche.tmdb ? (fiche.affiche ?? film.affiche) : (film.affiche ?? fiche.affiche)} fond={fiche.fond} connue={!fiche.chargement} infos={[film.annee ? String(film.annee) : '', fiche.duree ? duree(fiche.duree) : ''].filter(Boolean)} note={fiche.note ?? film.note} etiquettes={etiquettes(film.versions)}>
        <View style={styles.corps}>
          <Appui onPress={() => aller.lireFilm(id)} nom={commence ? `Reprendre, ${reste(commence.position, commence.duree)}` : 'Lecture'} style={styles.lecture}>
            <Icone nom="play" taille={21} couleur={couleurs.encre} />
            <Texte taille={18} gras={600} couleur={couleurs.encre}>
              {commence ? 'Reprendre' : 'Lecture'}
            </Texte>
            {commence && (
              <Texte taille={18} gras={500} couleur="rgba(16,17,22,.68)">
                {reste(commence.position, commence.duree)}
              </Texte>
            )}
          </Appui>
          {commence && <Barre part={progression(commence)} style={styles.barre} />}
          <View style={styles.actions}>
            <Action icone={dansListe ? 'check' : 'plus'} nom="Ma liste" selectionnee={dansListe} onPress={() => basculer(cle)} />
            {fiche.bandeAnnonce && <Action icone="clap" nom="Extrait" onPress={() => void WebBrowser.openBrowserAsync(`https://www.youtube.com/watch?v=${fiche.bandeAnnonce}`)} />}
            <Action icone="cast" nom="Sur la télé" onPress={() => aller.televiser({ film: id })} />
            <Action icone={iconeEtat(garde)} nom={direEtat(garde)} selectionnee={garde?.etat === 'fini'} progres={<Progres telechargement={garde} taille={52} />} onPress={() => (garde ? aller.telechargements() : version && telecharger(mediaFilm(film), version, film.affiche))} />
            {distinctes(film.versions).length > 1 && <Action icone="layers" nom="Version" onPress={() => setFeuille(true)} />}
          </View>
          {fiche.resume && (
            <Texte ligne={25} style={styles.resume}>
              {fiche.resume}
            </Texte>
          )}
          <View style={styles.tableau}>
            {tableau.map(([nom, valeur]) =>
              valeur ? (
                <View key={nom} style={styles.rang} accessible accessibilityLabel={`${nom} : ${valeur}`}>
                  <Texte taille={16} ligne={22} couleur="rgba(255,255,255,.7)" style={styles.nom}>
                    {nom}
                  </Texte>
                  <Texte taille={16} ligne={22} style={styles.valeur}>
                    {valeur}
                  </Texte>
                </View>
              ) : null,
            )}
          </View>
        </View>
        <Acteurs acteurs={fiche.acteurs ?? []} />
        <Rangee titre={fiche.saga ? `La saga ${fiche.saga.nom}` : ''} haut={26} donnees={saga} cle={(x) => x.id} rendre={(x) => <Affiche titre={x.titre} annee={x.annee} image={x.affiche} pastille={x.id === id ? 'Ce film' : undefined} largeur={124} onPress={x.id === id ? undefined : () => aller.film(x.id)} />} />
        <Rangee titre={autres?.memeGenre ? 'Dans le même genre' : 'À voir aussi'} haut={26} donnees={autres?.titres ?? []} cle={(x) => x.id} rendre={(x) => <Affiche titre={x.titre} annee={x.annee} image={x.affiche} largeur={124} onPress={() => aller.film(x.id)} />} />
      </Fiche>
      <ChoixVersion ouverte={feuille} cle={cle} genre="film" versions={film.versions} detail={`Le même film apparaît ${film.versions.length} fois dans tes listes. Tout est réuni ici.`} onFermer={() => setFeuille(false)} />
    </>
  );
}

function Action({ icone, nom, selectionnee, progres, onPress }: { icone: NomIcone; nom: string; selectionnee?: boolean; progres?: ReactNode; onPress: () => void }) {
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={nom} accessibilityState={{ selected: !!selectionnee }} onPress={onPress} style={styles.action}>
      <Verre interactif style={styles.rond}>
        {progres}
        <Icone nom={icone} taille={23} trait={2} />
      </Verre>
      <Texte taille={14} ligne={18} gras={500} centre uneLigne>
        {nom}
      </Texte>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  corps: { paddingHorizontal: MARGE },
  lecture: { marginTop: 20, height: 54, borderRadius: 27, backgroundColor: couleurs.blanc, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 8 },
  barre: { marginTop: 12, marginHorizontal: 27, backgroundColor: 'rgba(255,255,255,.26)' },
  actions: { marginTop: 20, flexDirection: 'row' },
  action: { flex: 1, alignItems: 'center', gap: 7 },
  rond: { width: 52, height: 52, borderRadius: 26, alignItems: 'center', justifyContent: 'center' },
  resume: { marginTop: 24 },
  tableau: { marginTop: 20, gap: 9 },
  rang: { flexDirection: 'row', gap: 12 },
  nom: { width: 104 },
  valeur: { flex: 1 },
});
