import * as WebBrowser from 'expo-web-browser';
import * as Clipboard from 'expo-clipboard';
import { Image } from 'expo-image';
import { useState } from 'react';
import { ActivityIndicator, StyleSheet, View } from 'react-native';
import { Appui } from '@/composants/Appui';
import { Champ } from '@/composants/Champ';
import { confirmer } from '@/composants/dialogues';
import { Icone } from '@/composants/Icone';
import { Texte } from '@/composants/Texte';
import { activerTmdb, retirerTmdb, useTmdb } from '@/etat/tmdb';
import { couleurs } from '@/theme';

const CREER = 'https://www.themoviedb.org/settings/api';
/** Le logo officiel, que TMDB demande de montrer. */
const LOGO = 'https://www.themoviedb.org/assets/2/v4/logos/v2/blue_short-8e7b30f73a4020692ccca9c88bafe5dcb6f8a62a4c6bc55cd9ba82bb2cd95f6c.svg';

/** Clé TMDB : à créer sur leur site, puis à coller ici. */
export function ReglageTmdb() {
  const active = useTmdb((e) => e.active);
  const [cle, setCle] = useState('');
  const [attente, setAttente] = useState(false);
  const [erreur, setErreur] = useState<string>();

  const activer = async (valeur: string) => {
    setAttente(true);
    const refus = await activerTmdb(valeur);
    setAttente(false);
    setErreur(refus);
    if (!refus) setCle('');
  };
  const coller = async () => {
    const texte = (await Clipboard.getStringAsync()).trim();
    if (!texte) return setErreur('Rien n’est copié.');
    setCle(texte);
    await activer(texte);
  };

  return (
    <View style={styles.carte}>
      <Texte taille={16} ligne={23}>
        {active ? 'Grandes images, acteurs, sagas et résumés en français viennent de TMDB.' : 'Grandes images, acteurs, sagas et résumés en français. Il faut une clé gratuite, à créer sur le site de TMDB.'}
      </Texte>
      {active ? (
        <Appui
          onPress={() => confirmer('Retirer la clé TMDB ?', 'Les fiches de ton fournisseur reviendront.', 'Retirer', () => void retirerTmdb())}
          style={styles.second}>
          <Texte taille={16} gras={600}>
            Retirer la clé
          </Texte>
        </Appui>
      ) : (
        <>
          <View style={styles.saisie}>
            <Champ
              nom="Clé TMDB"
              premier
              dernier
              value={cle}
              onChangeText={(v) => {
                setCle(v);
                setErreur(undefined);
              }}
              secureTextEntry
              returnKeyType="done"
              onSubmitEditing={() => cle.trim() && void activer(cle)}
            />
          </View>
          {erreur ? (
            <Texte taille={15} ligne={20} couleur={couleurs.rougeTexte} accessibilityLiveRegion="polite" style={styles.erreur}>
              {erreur}
            </Texte>
          ) : null}
          <View style={styles.boutons}>
            <Appui onPress={() => void WebBrowser.openBrowserAsync(CREER)} style={styles.second}>
              <Texte taille={16} gras={600}>
                Créer ma clé
              </Texte>
            </Appui>
            <Appui disabled={attente} onPress={() => void (cle.trim() ? activer(cle) : coller())} style={styles.premier}>
              {attente ? (
                <ActivityIndicator color={couleurs.encre} />
              ) : (
                <>
                  {!cle.trim() && <Icone nom="paste" taille={19} couleur={couleurs.encre} />}
                  <Texte taille={16} gras={600} couleur={couleurs.encre}>
                    {cle.trim() ? 'Activer' : 'Coller ma clé'}
                  </Texte>
                </>
              )}
            </Appui>
          </View>
        </>
      )}
      <View style={styles.credit}>
        <Image source={LOGO} contentFit="contain" accessibilityLabel="TMDB" style={styles.logo} />
        <Texte taille={13} ligne={18} couleur={couleurs.secondaire} style={styles.mention}>
          Le nom des films et des séries que tu ouvres est envoyé à TMDB, sauf ceux pour adultes. This product uses the TMDB API but is not endorsed or certified by TMDB.
        </Texte>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  carte: { padding: 16, borderRadius: 22, backgroundColor: 'rgba(255,255,255,.08)' },
  saisie: { marginTop: 14, borderRadius: 22, backgroundColor: 'rgba(255,255,255,.08)' },
  erreur: { marginTop: 10 },
  boutons: { marginTop: 14, flexDirection: 'row', gap: 10 },
  premier: { flex: 1, height: 48, borderRadius: 24, backgroundColor: couleurs.blanc, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 8 },
  second: { flex: 1, height: 48, borderRadius: 24, backgroundColor: couleurs.surface, alignItems: 'center', justifyContent: 'center' },
  credit: { marginTop: 16, flexDirection: 'row', gap: 14, alignItems: 'center' },
  logo: { width: 62, height: 27 },
  mention: { flex: 1 },
});
