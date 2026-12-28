import { aller } from '@/ecrans/aller';
import { useMoyen } from '@/etat/tele';
import { BoutonVerre } from './Verre';

/** Ouvre le choix de la télé, ou la télécommande ; blanc quand une télé est connectée. */
export function BoutonDiffusion({ taille = 46 }: { taille?: number }) {
  const connectee = !!useMoyen();
  return <BoutonVerre icone="cast" nom="Regarder sur la télé" taille={taille} selectionne={connectee} actif={connectee} onPress={() => aller.televiser()} />;
}
