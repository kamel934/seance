import { Image } from 'expo-image';
import { LinearGradient } from 'expo-linear-gradient';
import { useLocalSearchParams } from 'expo-router';
import { useRef, useState } from 'react';
import { ActivityIndicator, Pressable, StyleSheet, View, type HostInstance } from 'react-native';
import { Acteurs } from '@/composants/Acteurs';
import { Appui } from '@/composants/Appui';
import { Barre } from '@/composants/Barre';
import { BoutonTelechargement } from '@/composants/BoutonTelechargement';
import { Icone } from '@/composants/Icone';
import { Menu } from '@/composants/Menu';
import { Pastille } from '@/composants/Pastille';
import { Texte } from '@/composants/Texte';
import { BoutonVerre } from '@/composants/Verre';
import { distinctes, etiquettes } from '@/domaine/catalogue';
import { aLaTaille, teinte } from '@/domaine/images';
import { cle as cleReprise, episodeAVoir, progression, type Avancement } from '@/domaine/reprise';
import { duree, reste } from '@/domaine/temps';
import { aller } from '@/ecrans/aller';
import { ChoixVersion } from '@/ecrans/ChoixVersion';
import { Fiche } from '@/ecrans/Fiche';
import { Introuvable } from '@/ecrans/Introuvable';
import { useIndex } from '@/etat/catalogue';
import { recommencer, useFicheSerie, type Episode } from '@/etat/fiches';
import { mediaEpisode } from '@/etat/medias';
import { usePreferences } from '@/etat/preferences';
import { useInedits } from '@/etat/suivi';
import { telecharger, useTelechargement } from '@/etat/telechargements';
import { useSaisonTmdb } from '@/etat/tmdb';
import { lisible } from '@/etat/versions';
import { couleurs, MARGE } from '@/theme';

export default function FicheSerie() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const serie = useIndex().series.get(id);
  const fiche = useFicheSerie(serie);
  const [choisie, setChoisie] = useState<number>();
  const [menu, setMenu] = useState<number>();
  const [feuille, setFeuille] = useState(false);
  const bouton = useRef<HostInstance>(null);
  const cle = `serie:${id}`;
  const dansListe = usePreferences((e) => e.maListe.includes(cle));
  const basculer = usePreferences((e) => e.basculerListe);
  const avancements = usePreferences((e) => e.avancements);

  const saisons = [...new Set((fiche.episodes ?? []).map((e) => e.saison))];
  const suite = episodeAVoir(fiche.episodes ?? [], avancements, id);
  const saison = choisie ?? suite?.episode.saison ?? saisons[0] ?? 1;
  const details = useSaisonTmdb(saisons.length ? fiche.tmdb : undefined, saison);
  const inedits = useInedits(id);

  if (!serie) return <Introuvable titre="Cette série n’est plus dans tes sources" detail="Le fournisseur l’a peut-être retirée ou renommée." />;

  const episodes = fiche.episodes ?? [];
  const visibles = episodes
    .filter((e) => e.saison === saison)
    .map((e): Episode => {
      const t = details?.find((x) => x.numero === e.numero);
      return t ? { ...e, titre: e.titre ?? t.titre, resume: e.resume ?? t.resume, image: e.image ?? t.image, duree: e.duree ?? t.duree } : e;
    });
  const genre = (fiche.genres ?? serie.genres)?.[0];
  const fond = (fiche.tmdb && fiche.fond) || (serie.fond ?? fiche.fond);
  const versions = episodes[0]?.versions ?? serie.versions;
  const garder = (e: Episode) => {
    const media = mediaEpisode(serie, episodes, e.saison, e.numero);
    const version = media?.choisie ?? e.versions.find((v) => lisible('episode', v)) ?? e.versions[0];
    if (media && version) telecharger(media, version, serie.affiche);
  };
  return (
    <>
      <Fiche
        titre={serie.titre}
        annee={serie.annee}
        affiche={fiche.tmdb ? (fiche.affiche ?? serie.affiche) : (serie.affiche ?? fiche.affiche)}
        fond={fond}
        connue={!!fond || !fiche.chargement}
        infos={[genre ?? '', serie.annee ? String(serie.annee) : '', saisons.length ? `${saisons.length} saison${saisons.length > 1 ? 's' : ''}` : ''].filter(Boolean)}
        note={fiche.note ?? serie.note}
        etiquettes={etiquettes(versions)}>
        <View style={styles.corps}>
          <View style={styles.boutons}>
            <Appui disabled={!suite} onPress={() => suite && aller.lireEpisode(id, suite.episode.saison, suite.episode.numero)} style={[styles.lecture, !suite && styles.eteint]}>
              <Icone nom="play" taille={21} couleur={couleurs.encre} />
              <Texte taille={18} gras={600} couleur={couleurs.encre}>
                {suite ? `${suite.commence ? 'Reprendre' : 'Lecture'} S${suite.episode.saison} É${suite.episode.numero}` : 'Lecture'}
              </Texte>
            </Appui>
            <BoutonVerre icone={dansListe ? 'check' : 'plus'} nom={dansListe ? 'Retirer de ma liste' : 'Ajouter à ma liste'} selectionne={dansListe} taille={54} tailleIcone={24} trait={2.1} onPress={() => basculer(cle)} />
            {distinctes(versions).length > 1 && <BoutonVerre icone="layers" nom="Version" taille={54} tailleIcone={24} trait={2.1} onPress={() => setFeuille(true)} />}
          </View>
          {(fiche.resume ?? serie.resume) && (
            <Texte ligne={25} style={styles.resume}>
              {fiche.resume ?? serie.resume}
            </Texte>
          )}
          {fiche.chargement ? (
            <ActivityIndicator color={couleurs.blanc} style={styles.attente} />
          ) : !episodes.length ? (
            <View style={styles.attente}>
              <Texte taille={16} ligne={23} couleur={couleurs.secondaire}>
                {fiche.panne ? 'Les épisodes n’ont pas pu être chargés.' : 'Le fournisseur n’a pas encore mis d’épisode.'}
              </Texte>
              {fiche.panne && (
                <Appui onPress={() => recommencer(serie)} style={styles.reessayer}>
                  <Texte taille={16} gras={600}>
                    Réessayer
                  </Texte>
                </Appui>
              )}
            </View>
          ) : (
            <View style={styles.saison}>
              <Pressable ref={bouton} disabled={saisons.length < 2} accessibilityRole="button" accessibilityLabel={`Saison ${saison}, changer`} onPress={() => bouton.current?.measureInWindow((_x, y, _l, h) => setMenu(y + h))} style={styles.choixSaison}>
                <Texte taille={21} ligne={27} gras={700} serre={-0.3}>
                  Saison {saison}
                </Texte>
                {saisons.length > 1 && <Icone nom="down" taille={18} trait={2.6} />}
              </Pressable>
              <Texte taille={16} couleur="rgba(255,255,255,.74)">
                {visibles.length} épisode{visibles.length > 1 ? 's' : ''}
              </Texte>
            </View>
          )}
          {visibles.map((e) => (
            <LigneEpisode key={e.numero} episode={e} nouveau={inedits.has(`${e.saison}:${e.numero}`)} image={e.image ?? fond ?? serie.affiche} avancement={avancements[cleReprise({ genre: 'episode', id, saison: e.saison, numero: e.numero })]} cle={cleReprise({ genre: 'episode', id, saison: e.saison, numero: e.numero })} onGarder={() => garder(e)} onPress={() => aller.lireEpisode(id, e.saison, e.numero)} />
          ))}
        </View>
        <Acteurs acteurs={fiche.acteurs ?? []} />
      </Fiche>
      <ChoixVersion ouverte={feuille} cle={cle} genre="episode" versions={versions} detail={`La même série apparaît ${versions.length} fois dans tes listes. Tout est réuni ici.`} onFermer={() => setFeuille(false)} />
      {menu !== undefined && (
        <Menu nom="Saisons" choix={saisons.map((s) => ({ cle: String(s), nom: `Saison ${s}`, actif: s === saison, onPress: () => setChoisie(s) }))} position={{ left: MARGE - 6, top: menu, width: 200 }} onFermer={() => setMenu(undefined)} />
      )}
    </>
  );
}

function LigneEpisode({ episode: e, cle, nouveau, image, avancement, onPress, onGarder }: { episode: Episode; cle: string; nouveau: boolean; image?: string; avancement?: Avancement; onPress: () => void; onGarder: () => void }) {
  const garde = useTelechargement(cle);
  const commence = avancement && !avancement.vu && avancement.position > 0;
  const titre = e.titre ? `${e.numero}. ${e.titre}` : `Épisode ${e.numero}`;
  const detail = commence ? reste(avancement.position, avancement.duree) : e.duree ? duree(e.duree) : '';
  return (
    <View style={styles.episode}>
      <Appui nom={[titre, nouveau ? 'nouveau' : '', detail, avancement?.vu ? 'vu' : ''].filter(Boolean).join(', ')} onPress={onPress} style={styles.touche}>
        <View style={styles.ligne}>
          <View style={[styles.vignette, { backgroundColor: teinte(titre) }]}>
            {image ? <Image source={aLaTaille(image, 'vignette')} contentFit="cover" transition={160} style={[StyleSheet.absoluteFill, avancement?.vu && styles.vu]} /> : null}
            {nouveau && (
              <View style={styles.nouveau}>
                <Pastille nom="Nouveau" />
              </View>
            )}
            {commence && (
              <LinearGradient colors={['transparent', 'rgba(0,0,0,.6)']} style={styles.bas}>
                <Barre part={progression(avancement)} />
              </LinearGradient>
            )}
            {avancement?.vu && (
              <View style={styles.coche}>
                <Icone nom="check" taille={14} trait={3.2} couleur={couleurs.fond} />
              </View>
            )}
          </View>
          <View style={styles.textes}>
            <Texte ligne={22} gras={600} numberOfLines={3}>
              {titre}
            </Texte>
            {detail ? (
              <Texte taille={15} ligne={19} couleur="rgba(255,255,255,.76)">
                {detail.charAt(0).toUpperCase() + detail.slice(1)}
              </Texte>
            ) : null}
          </View>
        </View>
        {e.resume ? (
          <Texte taille={15} ligne={21} couleur="rgba(255,255,255,.76)" numberOfLines={4} style={styles.resumeEpisode}>
            {e.resume}
          </Texte>
        ) : null}
      </Appui>
      <View style={styles.garder}>
        <BoutonTelechargement telechargement={garde} nom={titre} onPress={garde ? aller.telechargements : onGarder} />
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  corps: { paddingHorizontal: MARGE },
  boutons: { marginTop: 20, flexDirection: 'row', gap: 10 },
  lecture: { flex: 1, height: 54, borderRadius: 27, backgroundColor: couleurs.blanc, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 8 },
  eteint: { opacity: 0.4 },
  resume: { marginTop: 20 },
  attente: { marginTop: 28 },
  reessayer: { marginTop: 14, height: 46, borderRadius: 23, paddingHorizontal: 22, alignSelf: 'flex-start', justifyContent: 'center', backgroundColor: couleurs.surface },
  saison: { marginTop: 20, height: 48, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  choixSaison: { height: 48, flexDirection: 'row', alignItems: 'center', gap: 6 },
  episode: { flexDirection: 'row', alignItems: 'flex-start', gap: 6 },
  touche: { flex: 1, paddingVertical: 10 },
  garder: { height: 104, justifyContent: 'center' },
  ligne: { flexDirection: 'row', alignItems: 'center', gap: 14 },
  vignette: { width: 150, height: 84, borderRadius: 10, overflow: 'hidden' },
  vu: { opacity: 0.62 },
  nouveau: { position: 'absolute', left: 7, top: 7 },
  bas: { position: 'absolute', left: 0, right: 0, bottom: 0, height: 36, justifyContent: 'flex-end', paddingHorizontal: 9, paddingBottom: 8 },
  coche: { position: 'absolute', right: 7, bottom: 7, width: 22, height: 22, borderRadius: 11, backgroundColor: couleurs.blanc, alignItems: 'center', justifyContent: 'center' },
  textes: { flex: 1, gap: 3 },
  resumeEpisode: { marginTop: 8 },
});
