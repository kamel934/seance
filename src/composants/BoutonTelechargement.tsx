import { Pressable, StyleSheet, View } from 'react-native';
import Svg, { Circle } from 'react-native-svg';
import type { Telechargement } from '@/domaine/telechargements';
import { couleurs } from '@/theme';
import { Icone, type NomIcone } from './Icone';

const ICONES: Record<Telechargement['etat'], NomIcone> = { attente: 'clock', cours: 'pause', pause: 'download', fini: 'check', echec: 'refresh' };
const NOMS: Record<Telechargement['etat'], string> = { attente: 'En attente', cours: 'En cours', pause: 'En pause', fini: 'Téléchargé', echec: 'Échec' };

export const direEtat = (t: Telechargement | undefined): string => (t ? (t.etat === 'cours' && t.total ? `${Math.floor((t.recu / t.total) * 100)} %` : NOMS[t.etat]) : 'Télécharger');
export const iconeEtat = (t: Telechargement | undefined): NomIcone => (t ? ICONES[t.etat] : 'download');

/** Rond qui se remplit autour de l’icône pendant le téléchargement. */
export function Progres({ telechargement: t, taille }: { telechargement?: Telechargement; taille: number }) {
  if (!t || t.etat === 'fini' || t.etat === 'echec' || !t.total) return null;
  const rayon = taille / 2 - 1.5;
  const tour = 2 * Math.PI * rayon;
  return (
    <View pointerEvents="none" style={StyleSheet.absoluteFill}>
      <Svg width={taille} height={taille} style={styles.tourne}>
        <Circle cx={taille / 2} cy={taille / 2} r={rayon} stroke="rgba(255,255,255,.24)" strokeWidth={3} fill="none" />
        <Circle cx={taille / 2} cy={taille / 2} r={rayon} stroke={couleurs.blanc} strokeWidth={3} strokeLinecap="round" strokeDasharray={[tour * Math.min(1, t.recu / t.total), tour]} fill="none" />
      </Svg>
    </View>
  );
}

/** Petit bouton à côté d’un épisode. */
export function BoutonTelechargement({ telechargement: t, nom, onPress }: { telechargement?: Telechargement; nom: string; onPress: () => void }) {
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={`${direEtat(t)}, ${nom}`} onPress={onPress} style={styles.bouton}>
      <View style={styles.rond}>
        <Progres telechargement={t} taille={34} />
        <Icone nom={iconeEtat(t)} taille={t?.etat === 'cours' ? 15 : 22} couleur={t?.etat === 'echec' ? couleurs.rougeTexte : couleurs.blanc} />
      </View>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  tourne: { transform: [{ rotate: '-90deg' }] },
  bouton: { width: 48, height: 48, marginRight: -10, alignItems: 'center', justifyContent: 'center' },
  rond: { width: 34, height: 34, alignItems: 'center', justifyContent: 'center' },
});
