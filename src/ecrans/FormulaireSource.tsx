import * as Clipboard from 'expo-clipboard';
import { useState } from 'react';
import { ActivityIndicator, Pressable, StyleSheet, View } from 'react-native';
import { Appui } from '@/composants/Appui';
import { Champ } from '@/composants/Champ';
import { Icone } from '@/composants/Icone';
import { Segments } from '@/composants/Segments';
import { Texte } from '@/composants/Texte';
import { verifier } from '@/domaine/charger';
import { ErreurSource } from '@/domaine/reseau';
import { lireMessage, nettoyerServeur, type Acces, type Source } from '@/domaine/source';
import { actualiser } from '@/etat/catalogue';
import { choisirFichier, type FichierChoisi } from '@/etat/fichierM3u';
import { nomLibre, useSources } from '@/etat/sources';
import { listes } from '@/etat/stockage';
import { couleurs } from '@/theme';

type Type = Acces['genre'];
const TYPES: { cle: Type; nom: string }[] = [
  { cle: 'xtream', nom: 'Xtream Codes' },
  { cle: 'm3u', nom: 'Lien M3U' },
  { cle: 'fichier', nom: 'Fichier' },
];
const VIERGE = { serveur: '', utilisateur: '', motDePasse: '', lien: '', guide: '' };
const AIDE = 'Les champs se remplissent tout seuls.';

const memes = (a: Acces, b: Acces) =>
  (a.genre === 'xtream' && b.genre === 'xtream' && a.serveur === b.serveur && a.utilisateur === b.utilisateur) || (a.genre === 'm3u' && b.genre === 'm3u' && a.lien === b.lien);

/** Codes Xtream, lien M3U ou fichier : vérifie l’accès, puis ajoute la source. */
export function FormulaireSource({ onAjoutee }: { onAjoutee?: (source: Source) => void }) {
  const [type, setType] = useState<Type>('xtream');
  const [champs, setChamps] = useState(VIERGE);
  const [fichier, setFichier] = useState<FichierChoisi>();
  const [aide, setAide] = useState(AIDE);
  const [clair, setClair] = useState(false);
  const [attente, setAttente] = useState(false);
  const [erreur, setErreur] = useState<string>();

  const ecrire = (nom: keyof typeof VIERGE) => (valeur: string) => {
    setChamps((c) => ({ ...c, [nom]: valeur }));
    setErreur(undefined);
  };
  const pret = type === 'xtream' ? !!(champs.serveur.trim() && champs.utilisateur.trim() && champs.motDePasse.trim()) : type === 'm3u' ? !!champs.lien.trim() : !!fichier;

  const coller = async () => {
    const lu = lireMessage(await Clipboard.getStringAsync());
    if (!lu) return setAide('Aucun code trouvé dans ce que tu as copié.');
    if (lu.genre === 'xtream') setChamps({ ...VIERGE, serveur: lu.serveur, utilisateur: lu.utilisateur, motDePasse: lu.motDePasse });
    else setChamps({ ...VIERGE, lien: lu.lien, guide: lu.guide ?? '' });
    setType(lu.genre);
    setErreur(undefined);
    setAide('Champs remplis, il reste à se connecter.');
  };

  const lireAcces = async (): Promise<Acces> => {
    if (type === 'xtream') {
      const serveur = nettoyerServeur(champs.serveur);
      if (!serveur) throw new ErreurSource('injoignable');
      return { genre: 'xtream', serveur, utilisateur: champs.utilisateur.trim(), motDePasse: champs.motDePasse.trim() };
    }
    const guide = champs.guide.trim();
    if (type === 'm3u') return { genre: 'm3u', lien: champs.lien.trim(), ...(guide ? { guide } : {}) };
    const chemin = `liste-${Date.now().toString(36)}.m3u`;
    await listes.ecrire(chemin, fichier?.texte ?? '');
    return { genre: 'fichier', chemin, nomFichier: fichier?.nom ?? '' };
  };

  const connecter = async () => {
    if (!pret || attente) return;
    setAttente(true);
    setErreur(undefined);
    try {
      const { acces, ...compte } = await verifier(await lireAcces());
      const { sources, ajouter } = useSources.getState();
      if (sources.some((s) => memes(s.acces, acces))) return setErreur('Cette source est déjà dans ta liste.');
      const source = await ajouter({ nom: nomLibre(sources), acces, ...compte });
      setChamps(VIERGE);
      setFichier(undefined);
      setAide(AIDE);
      void actualiser(source);
      onAjoutee?.(source);
    } catch (e) {
      setErreur(e instanceof ErreurSource ? e.message : 'La connexion a échoué. Vérifie l’adresse et réessaie.');
    } finally {
      setAttente(false);
    }
  };

  const envoyer = { onSubmitEditing: () => void connecter(), returnKeyType: 'go' as const };
  const adresse = { keyboardType: 'url' as const, textContentType: 'none' as const, autoComplete: 'off' as const };
  return (
    <View>
      <Segments
        choix={TYPES}
        actif={type}
        onChoisir={(t) => {
          setType(t);
          setErreur(undefined);
          setAide(AIDE);
        }}
      />
      {type !== 'fichier' && (
        <Appui nom={`Coller le message reçu. ${aide}`} onPress={() => void coller()} style={styles.coller}>
          <View style={styles.vignette}>
            <Icone nom="paste" taille={23} couleur={couleurs.fond} />
          </View>
          <View style={styles.souple}>
            <Texte ligne={22} gras={600}>
              Coller le message reçu
            </Texte>
            <Texte taille={15} ligne={19} couleur={couleurs.secondaire}>
              {aide}
            </Texte>
          </View>
        </Appui>
      )}

      {type === 'xtream' && (
        <View style={styles.groupe}>
          <Champ premier nom="Serveur" value={champs.serveur} onChangeText={ecrire('serveur')} placeholder="http://exemple.tv:8080" {...adresse} />
          <Champ nom="Identifiant" value={champs.utilisateur} onChangeText={ecrire('utilisateur')} placeholder="Obligatoire" autoComplete="off" textContentType="none" />
          <Champ
            dernier
            nom="Mot de passe"
            value={champs.motDePasse}
            onChangeText={ecrire('motDePasse')}
            placeholder="Obligatoire"
            secureTextEntry={!clair}
            autoComplete="off"
            textContentType="none"
            {...envoyer}
            droite={
              <Pressable accessibilityRole="button" accessibilityLabel={clair ? 'Cacher le mot de passe' : 'Afficher le mot de passe'} onPress={() => setClair(!clair)} style={styles.oeil}>
                <Icone nom={clair ? 'eyeoff' : 'eye'} taille={22} />
              </Pressable>
            }
          />
        </View>
      )}
      {type === 'm3u' && (
        <View style={styles.groupe}>
          <Champ premier nom="Lien" value={champs.lien} onChangeText={ecrire('lien')} placeholder="http://exemple.tv/liste.m3u" {...adresse} />
          <Champ dernier nom="Guide TV" value={champs.guide} onChangeText={ecrire('guide')} placeholder="Facultatif" {...adresse} {...envoyer} />
        </View>
      )}
      {type === 'fichier' && (
        <Appui onPress={() => void choisirFichier().then((f) => f && setFichier(f), () => setErreur('Ce fichier n’a pas pu être lu.'))} style={styles.fichier}>
          <Icone nom="file" taille={28} />
          <Texte gras={600} uneLigne style={styles.nomFichier}>
            {fichier?.nom ?? 'Choisir un fichier .m3u'}
          </Texte>
        </Appui>
      )}

      {erreur && (
        <Texte taille={16} ligne={22} couleur={couleurs.rougeTexte} accessibilityLiveRegion="polite" style={styles.erreur}>
          {erreur}
        </Texte>
      )}
      <Appui onPress={() => void connecter()} accessibilityState={{ disabled: !pret, busy: attente }} style={[styles.bouton, !pret && styles.eteint]}>
        {attente && <ActivityIndicator color={couleurs.encre} />}
        <Texte taille={18} gras={600} couleur={pret ? couleurs.encre : 'rgba(255,255,255,.78)'}>
          {attente ? 'Connexion…' : type === 'fichier' ? 'Ajouter la liste' : 'Se connecter'}
        </Texte>
      </Appui>
      <View style={styles.garantie}>
        <Icone nom="lock" taille={18} couleur="rgba(255,255,255,.74)" />
        <Texte taille={15} ligne={20} couleur="rgba(255,255,255,.74)">
          Les codes restent dans cet iPhone.
        </Texte>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  coller: { marginTop: 14, minHeight: 70, paddingHorizontal: 16, paddingVertical: 12, borderRadius: 22, backgroundColor: 'rgba(255,255,255,.08)', flexDirection: 'row', alignItems: 'center', gap: 14 },
  vignette: { width: 42, height: 42, borderRadius: 12, backgroundColor: couleurs.blanc, alignItems: 'center', justifyContent: 'center' },
  souple: { flex: 1 },
  groupe: { marginTop: 12, borderRadius: 22, backgroundColor: 'rgba(255,255,255,.08)' },
  oeil: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center' },
  fichier: { marginTop: 14, height: 113, borderRadius: 22, backgroundColor: 'rgba(255,255,255,.08)', alignItems: 'center', justifyContent: 'center', gap: 8 },
  nomFichier: { maxWidth: '86%' },
  erreur: { marginTop: 14, marginHorizontal: 4 },
  bouton: { marginTop: 18, height: 54, borderRadius: 27, backgroundColor: couleurs.blanc, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 9 },
  eteint: { backgroundColor: 'rgba(255,255,255,.2)' },
  garantie: { marginTop: 16, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 8 },
});
