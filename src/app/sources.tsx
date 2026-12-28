import { router, useLocalSearchParams } from 'expo-router';
import { useEffect, useRef, useState, type ReactNode } from 'react';
import { ActivityIndicator, Pressable, ScrollView, StyleSheet, Switch, View, type ScrollViewInstance } from 'react-native';
import Animated, { FadeIn } from 'react-native-reanimated';
import { Appui } from '@/composants/Appui';
import { confirmer, demanderTexte } from '@/composants/dialogues';
import { Feuille } from '@/composants/Feuille';
import { Icone, type NomIcone } from '@/composants/Icone';
import { Ligne } from '@/composants/Ligne';
import { useMarges } from '@/composants/marges';
import { Titre } from '@/composants/Rangee';
import { Texte } from '@/composants/Texte';
import { BoutonVerre } from '@/composants/Verre';
import type { Catalogue } from '@/domaine/catalogue';
import type { Source } from '@/domaine/source';
import { date, nombre, octets } from '@/domaine/temps';
import { aller } from '@/ecrans/aller';
import { direAvancee } from '@/ecrans/Chargement';
import { FormulaireSource } from '@/ecrans/FormulaireSource';
import { ReglageTmdb } from '@/ecrans/ReglageTmdb';
import { actualiser, oublierCatalogue, useCatalogues, useLangues, type Suivi } from '@/etat/catalogue';
import { usePreferences } from '@/etat/preferences';
import { GENRES_SOURCE, useSources } from '@/etat/sources';
import { useTelechargements } from '@/etat/telechargements';
import { couleurs, MARGE } from '@/theme';

const ICONES: Record<Source['acces']['genre'], NomIcone> = { xtream: 'server', m3u: 'link', fichier: 'file' };

const compter = (n: number, mot: string) => `${nombre(n)} ${mot}${n > 1 ? 's' : ''}`;
const contenu = (c: Catalogue) => [c.chaines.length && compter(c.chaines.length, 'chaîne'), c.films.length && compter(c.films.length, 'film'), c.series.length && compter(c.series.length, 'série')].filter(Boolean).join(', ');

export default function Reglages() {
  const { ajouter } = useLocalSearchParams<{ ajouter?: string }>();
  const { top, bottom } = useMarges();
  const sources = useSources((e) => e.sources);
  const { suivi, parSource } = useCatalogues();
  const { adultes } = usePreferences();
  const gardes = useTelechargements((e) => e.liste);
  const { proposees, choisies } = useLangues();
  const [feuille, setFeuille] = useState<'langues'>();
  const [ouverte, setOuverte] = useState<string>();
  const [nouvelle, setNouvelle] = useState<string>();
  const page = useRef<ScrollViewInstance>(null);
  const formulaire = useRef(0);

  // « Ajouter une source » dans le menu de l’accueil : on arrive sur le formulaire.
  useEffect(() => {
    if (!ajouter) return;
    const attente = setTimeout(() => page.current?.scrollTo({ y: formulaire.current - 12, animated: true }), 380);
    return () => clearTimeout(attente);
  }, [ajouter]);

  const detaillee = sources.find((s) => s.id === ouverte);
  const noms = proposees.filter((l) => choisies.includes(l.code)).map((l) => l.nom);
  return (
    <View style={styles.page}>
      <ScrollView
        ref={page}
        contentInsetAdjustmentBehavior="never"
        automaticallyAdjustKeyboardInsets
        keyboardShouldPersistTaps="handled"
        keyboardDismissMode="interactive"
        contentContainerStyle={{ paddingTop: top + 64, paddingBottom: bottom + 24 }}
        scrollIndicatorInsets={{ top: 64 }}>
        <Titre titre="Sources" />
        <View style={styles.carte}>
          {sources.map((s, i) => (
            <LigneSource key={s.id} source={s} suivi={suivi[s.id]} catalogue={parSource[s.id]} premiere={i === 0} onOuvrir={() => setOuverte(s.id)} />
          ))}
        </View>

        <View style={styles.section}>
          <Titre titre="Hors connexion" />
        </View>
        <View style={styles.carte}>
          <Reglage nom="Téléchargements" onPress={aller.telechargements} premier>
            <Texte couleur={couleurs.secondaire} uneLigne style={styles.valeur}>
              {gardes.length ? octets(gardes.reduce((n, t) => n + t.recu, 0)) : 'Aucun'}
            </Texte>
            <Icone nom="right" taille={18} trait={2.2} couleur={couleurs.discret} />
          </Reglage>
        </View>

        <View style={styles.section}>
          <Titre titre="Affichage" />
        </View>
        <View style={styles.carte}>
          {proposees.length > 1 && (
            <Reglage nom="Langues" onPress={() => setFeuille('langues')} premier>
              <Texte couleur={couleurs.secondaire} uneLigne style={styles.valeur}>
                {noms.length ? noms.join(', ') : 'Toutes'}
              </Texte>
              <Icone nom="right" taille={18} trait={2.2} couleur={couleurs.discret} />
            </Reglage>
          )}
          <Reglage nom="Contenu pour adultes" premier={proposees.length < 2}>
            <Switch value={adultes} onValueChange={(v) => void usePreferences.setState({ adultes: v })} trackColor={{ true: '#34c759', false: 'rgba(255,255,255,.2)' }} thumbColor={couleurs.blanc} accessibilityLabel="Contenu pour adultes" />
          </Reglage>
        </View>

        <View style={styles.section}>
          <Titre titre="Fiches détaillées" />
        </View>
        <View style={styles.marges}>
          <ReglageTmdb />
        </View>

        <View style={styles.section} onLayout={(e) => (formulaire.current = e.nativeEvent.layout.y)}>
          <Titre titre="Ajouter une source" />
        </View>
        <View style={styles.marges}>
          {nouvelle && parSource[nouvelle] ? <Ajoutee catalogue={parSource[nouvelle]} onOuvrir={() => ouvrir(nouvelle)} /> : null}
          <FormulaireSource onAjoutee={(s) => setNouvelle(s.id)} />
        </View>
      </ScrollView>

      <View style={[styles.haut, { paddingTop: top }]}>
        <BoutonVerre icone="left" nom="Retour" trait={2.4} onPress={aller.retour} />
        <Texte taille={28} ligne={34} gras={700} serre={-0.6} accessibilityRole="header">
          Réglages
        </Texte>
      </View>

      <Feuille ouverte={feuille === 'langues'} titre="Langues" detail="Choisis les listes à afficher. Le reste du catalogue est masqué, pas supprimé." onFermer={() => setFeuille(undefined)}>
        <Ligne nom="Toutes" actif={!choisies.length} onPress={() => usePreferences.setState({ langues: [] })} />
        {proposees.map((l) => (
          <Ligne key={l.code} nom={l.nom} detail={compter(l.nombre, 'titre')} actif={choisies.includes(l.code)} onPress={() => usePreferences.setState({ langues: choisies.includes(l.code) ? choisies.filter((c) => c !== l.code) : [...choisies, l.code] })} />
        ))}
      </Feuille>

      <Feuille ouverte={!!detaillee} titre={detaillee?.nom ?? ''} detail={detaillee && detailler(detaillee, parSource[detaillee.id])} onFermer={() => setOuverte(undefined)}>
        {detaillee && (
          <>
            <Ligne nom="Actualiser" icone="refresh" onPress={() => fermerPuis(() => void actualiser(detaillee))} />
            <Ligne nom="Renommer" icone="paste" onPress={() => fermerPuis(() => demanderTexte('Nom de la source', detaillee.nom, (nom) => void useSources.getState().modifier(detaillee.id, { nom })))} />
            <Ligne
              nom="Retirer"
              icone="trash"
              onPress={() =>
                fermerPuis(() =>
                  confirmer(`Retirer ${detaillee.nom} ?`, 'Ses codes et son catalogue seront effacés de cet iPhone. Tes favoris sont conservés.', 'Retirer', () => {
                    oublierCatalogue(detaillee.id);
                    void useSources.getState().retirer(detaillee.id);
                  }),
                )
              }
            />
          </>
        )}
      </Feuille>
    </View>
  );

  /** iOS n’affiche pas de question par-dessus un panneau qui se referme. */
  function fermerPuis(faire: () => void) {
    setOuverte(undefined);
    setTimeout(faire, 320);
  }
}

function ouvrir(id: string) {
  useSources.getState().choisir(id);
  router.dismissTo('/');
}

const detailler = (s: Source, c: Catalogue | undefined) =>
  [GENRES_SOURCE[s.acces.genre], s.acces.genre === 'fichier' ? s.acces.nomFichier : '', c ? contenu(c) : '', s.fin ? `Abonnement jusqu’au ${date(s.fin)}` : '', s.connexions ? `${s.connexions} écran${s.connexions > 1 ? 's' : ''} à la fois` : ''].filter(Boolean).join('\n');

function LigneSource({ source: s, suivi, catalogue, premiere, onOuvrir }: { source: Source; suivi?: Suivi; catalogue?: Catalogue; premiere: boolean; onOuvrir: () => void }) {
  const charge = suivi?.phase === 'chargement';
  const erreur = suivi?.phase === 'erreur' ? suivi.erreur : undefined;
  const genre = s.acces.genre === 'xtream' ? 'Xtream' : GENRES_SOURCE[s.acces.genre];
  const detail = charge ? direAvancee(suivi.avancee) : (erreur ?? (s.fin ? `${genre}, jusqu’au ${date(s.fin)}` : catalogue ? `${genre}, ${compter(catalogue.chaines.length || catalogue.films.length, catalogue.chaines.length ? 'chaîne' : 'film')}` : genre));
  return (
    <View style={[styles.source, !premiere && styles.filet]}>
      <Pressable accessibilityRole="button" accessibilityLabel={`${s.nom}, ${detail}`} onPress={onOuvrir} style={styles.lien}>
        <View style={styles.vignette}>
          <Icone nom={ICONES[s.acces.genre]} taille={22} />
        </View>
        <View style={styles.souple}>
          <Texte ligne={22} gras={600} uneLigne>
            {s.nom}
          </Texte>
          <Texte taille={15} ligne={19} couleur={erreur ? couleurs.rougeTexte : couleurs.secondaire} numberOfLines={erreur ? 3 : 1}>
            {detail}
          </Texte>
        </View>
      </Pressable>
      <Pressable accessibilityRole="button" accessibilityLabel={`Actualiser ${s.nom}`} disabled={charge} onPress={() => void actualiser(s)} style={styles.actualiser}>
        {charge ? <ActivityIndicator color={couleurs.blanc} /> : <Icone nom={suivi?.phase === 'pret' ? 'check' : 'refresh'} taille={21} trait={suivi?.phase === 'pret' ? 2.4 : 1.8} />}
      </Pressable>
    </View>
  );
}

function Reglage({ nom, premier, onPress, children }: { nom: string; premier?: boolean; onPress?: () => void; children: ReactNode }) {
  const style = [styles.reglage, !premier && styles.filet];
  const interieur = (
    <>
      <Texte gras={500}>{nom}</Texte>
      {children}
    </>
  );
  // Sans action, la ligne ne doit pas cacher à VoiceOver l’interrupteur qu’elle contient.
  if (!onPress) return <View style={style}>{interieur}</View>;
  return (
    <Pressable accessibilityRole="button" onPress={onPress} style={style}>
      {interieur}
    </Pressable>
  );
}

function Ajoutee({ catalogue, onOuvrir }: { catalogue: Catalogue; onOuvrir: () => void }) {
  return (
    <Animated.View entering={FadeIn} style={styles.ajoutee}>
      <View style={styles.souple}>
        <View style={styles.reussite}>
          <Icone nom="check" taille={20} trait={2.6} />
          <Texte ligne={22} gras={600}>
            Source ajoutée
          </Texte>
        </View>
        <Texte taille={15} ligne={20} couleur="rgba(255,255,255,.76)">
          {contenu(catalogue)}
        </Texte>
      </View>
      <Appui onPress={onOuvrir} style={styles.ouvrir}>
        <Texte gras={600} couleur={couleurs.encre}>
          Ouvrir
        </Texte>
      </Appui>
    </Animated.View>
  );
}

const styles = StyleSheet.create({
  page: { flex: 1, backgroundColor: couleurs.fond },
  haut: { position: 'absolute', top: 0, left: 0, right: 0, paddingHorizontal: MARGE, paddingBottom: 10, flexDirection: 'row', alignItems: 'center', gap: 14, backgroundColor: couleurs.fond },
  carte: { marginHorizontal: MARGE, paddingHorizontal: 16, borderRadius: 22, backgroundColor: 'rgba(255,255,255,.08)' },
  section: { paddingTop: 28 },
  marges: { paddingHorizontal: MARGE },
  filet: { borderTopWidth: 1, borderTopColor: couleurs.filet },
  source: { minHeight: 72, flexDirection: 'row', alignItems: 'center' },
  lien: { flex: 1, minHeight: 72, paddingVertical: 12, flexDirection: 'row', alignItems: 'center', gap: 14 },
  vignette: { width: 42, height: 42, borderRadius: 12, backgroundColor: 'rgba(255,255,255,.14)', alignItems: 'center', justifyContent: 'center' },
  souple: { flex: 1 },
  actualiser: { width: 44, height: 44, marginRight: -10, alignItems: 'center', justifyContent: 'center' },
  reglage: { minHeight: 56, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 10 },
  valeur: { flex: 1, textAlign: 'right' },
  ajoutee: { marginBottom: 18, padding: 16, borderRadius: 22, backgroundColor: 'rgba(255,255,255,.08)', flexDirection: 'row', alignItems: 'center', gap: 12 },
  reussite: { flexDirection: 'row', alignItems: 'center', gap: 7 },
  ouvrir: { height: 50, borderRadius: 25, paddingHorizontal: 22, backgroundColor: couleurs.blanc, alignItems: 'center', justifyContent: 'center' },
});
