import { Image } from 'expo-image';
import { Pressable, ScrollView, StyleSheet, View } from 'react-native';
import { Attente } from '@/composants/Attente';
import { Barre } from '@/composants/Barre';
import { iconeEtat } from '@/composants/BoutonTelechargement';
import { confirmer } from '@/composants/dialogues';
import { Icone, type NomIcone } from '@/composants/Icone';
import { useMarges } from '@/composants/marges';
import { Texte } from '@/composants/Texte';
import { BoutonVerre } from '@/composants/Verre';
import { aLaTaille, teinte } from '@/domaine/images';
import type { Repere } from '@/domaine/reprise';
import type { Telechargement } from '@/domaine/telechargements';
import { octets } from '@/domaine/temps';
import { aller } from '@/ecrans/aller';
import { magasin } from '@/etat/magasin';
import { telechargements, useTelechargements } from '@/etat/telechargements';
import { couleurs, MARGE } from '@/theme';

const cible = (r: Repere) => (r.genre === 'film' ? { film: r.id } : { serie: r.id, saison: r.saison ?? 0, numero: r.numero ?? 0 });

/** Films et épisodes gardés sur l’iPhone. */
export default function Telechargements() {
  const { top, bottom } = useMarges();
  const liste = useTelechargements((e) => e.liste);
  const garde = liste.reduce((n, t) => n + t.recu, 0);
  const libre = magasin.libre();
  return (
    <View style={styles.page}>
      {liste.length ? (
        <ScrollView contentInsetAdjustmentBehavior="never" contentContainerStyle={{ paddingTop: top + 64, paddingBottom: bottom + 24 }} scrollIndicatorInsets={{ top: 64 }}>
          <Texte taille={16} ligne={22} couleur={couleurs.secondaire} style={styles.place}>
            {`${octets(garde)} sur l’iPhone${Number.isFinite(libre) ? `, ${octets(libre)} libres` : ''}`}
          </Texte>
          {[...liste].reverse().map((t) => (
            <Garde key={t.cle} telechargement={t} />
          ))}
          <Texte taille={15} ligne={21} couleur={couleurs.secondaire} style={styles.note}>
            Pendant un téléchargement, ton abonnement compte un écran de plus. Sur une Apple TV, le fichier part de l’iPhone ; un Chromecast le redemande à ton fournisseur, il lui faut donc Internet.
          </Texte>
        </ScrollView>
      ) : (
        <Attente titre="Rien sur l’iPhone" detail="Touche « Télécharger » sur une fiche pour regarder sans connexion." />
      )}
      <View style={[styles.haut, { paddingTop: top }]}>
        <BoutonVerre icone="left" nom="Retour" trait={2.4} onPress={aller.retour} />
        <Texte taille={28} ligne={34} gras={700} serre={-0.6} accessibilityRole="header">
          Téléchargements
        </Texte>
      </View>
    </View>
  );
}

const poids = (t: Telechargement) => (t.total ? `${octets(t.recu)} sur ${octets(t.total)}` : octets(t.recu));
function detailler(t: Telechargement): string {
  if (t.etat === 'echec') return t.erreur ?? '';
  if (t.etat === 'fini') return octets(t.total);
  if (t.etat === 'attente') return 'En attente';
  return t.etat === 'pause' ? `En pause, ${poids(t)}` : t.recu ? poids(t) : 'Vérification auprès du fournisseur';
}

function Garde({ telechargement: t }: { telechargement: Telechargement }) {
  const { repere: r } = t;
  const nom = [r.titre, t.sousTitre].filter(Boolean).join(', ');
  const fini = t.etat === 'fini';
  const agir = () => (t.etat === 'cours' || t.etat === 'attente' ? telechargements.pause(t.cle) : telechargements.reprendre(t.cle));
  const retirer = () => confirmer(`Supprimer ${r.titre} ?`, 'Le fichier sera effacé de cet iPhone. Le titre reste chez ton fournisseur.', 'Supprimer', () => telechargements.retirer(t.cle));
  const image = r.image ?? t.affiche;
  return (
    <View style={styles.rang}>
      <Pressable accessibilityRole="button" accessibilityLabel={`${fini ? 'Lire ' : ''}${nom}, ${detailler(t)}`} disabled={!fini} onPress={() => (r.genre === 'film' ? aller.lireFilm(r.id) : aller.lireEpisode(r.id, r.saison ?? 0, r.numero ?? 0))} style={styles.lien}>
        <View style={[styles.vignette, { backgroundColor: teinte(r.titre) }]}>
          {image ? <Image source={aLaTaille(image, 'vignette')} contentFit="cover" contentPosition={{ top: '28%', left: '50%' }} transition={160} style={StyleSheet.absoluteFill} /> : null}
          {fini && <Icone nom="play" taille={22} />}
        </View>
        <View style={styles.textes}>
          <Texte ligne={22} gras={600} uneLigne>
            {r.titre}
          </Texte>
          {t.sousTitre ? (
            <Texte taille={15} ligne={20} uneLigne>
              {t.sousTitre}
            </Texte>
          ) : null}
          <Texte taille={15} ligne={20} couleur={t.etat === 'echec' ? couleurs.rougeTexte : couleurs.secondaire} numberOfLines={t.etat === 'echec' ? 4 : 1}>
            {detailler(t)}
          </Texte>
          {!fini && t.etat !== 'echec' && <Barre part={t.total ? t.recu / t.total : 0} style={styles.barre} />}
        </View>
      </Pressable>
      {fini ? (
        <Bouton icone="cast" nom={`Regarder ${nom} sur la télé`} onPress={() => aller.televiser(cible(r))} />
      ) : (
        <Bouton icone={t.etat === 'attente' ? 'pause' : iconeEtat(t)} nom={`${t.etat === 'cours' || t.etat === 'attente' ? 'Mettre en pause' : t.etat === 'pause' ? 'Reprendre' : 'Réessayer'} ${nom}`} onPress={agir} />
      )}
      <Bouton icone="trash" nom={`Supprimer ${nom}`} onPress={retirer} />
    </View>
  );
}

function Bouton({ icone, nom, onPress }: { icone: NomIcone; nom: string; onPress: () => void }) {
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={nom} onPress={onPress} style={styles.bouton}>
      <Icone nom={icone} taille={22} />
    </Pressable>
  );
}

const styles = StyleSheet.create({
  page: { flex: 1, backgroundColor: couleurs.fond },
  haut: { position: 'absolute', top: 0, left: 0, right: 0, paddingHorizontal: MARGE, paddingBottom: 10, flexDirection: 'row', alignItems: 'center', gap: 14, backgroundColor: couleurs.fond },
  place: { marginHorizontal: MARGE, marginBottom: 8 },
  rang: { paddingLeft: MARGE, paddingRight: 10, flexDirection: 'row', alignItems: 'center' },
  lien: { flex: 1, minHeight: 92, paddingVertical: 8, flexDirection: 'row', alignItems: 'center', gap: 14 },
  vignette: { width: 112, height: 68, borderRadius: 10, overflow: 'hidden', alignItems: 'center', justifyContent: 'center' },
  textes: { flex: 1 },
  barre: { marginTop: 7, marginRight: 8 },
  bouton: { width: 44, height: 48, alignItems: 'center', justifyContent: 'center' },
  note: { marginTop: 18, marginHorizontal: MARGE },
});
