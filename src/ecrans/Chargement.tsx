import type { ReactNode } from 'react';
import { Attente } from '@/composants/Attente';
import type { Avancee } from '@/domaine/charger';
import { nombre } from '@/domaine/temps';
import { actualiser, useCatalogues } from '@/etat/catalogue';
import { TOUTES, useSources } from '@/etat/sources';

const ETAPES: Record<Avancee['etape'], string> = {
  chaines: 'Lecture des chaînes…',
  films: 'Lecture des films…',
  series: 'Lecture des séries…',
  liste: 'Lecture de la liste…',
  rangement: 'Réunion des doublons et rangement…',
};

export const direAvancee = (a: Avancee | undefined) => (a ? (a.etape === 'liste' && a.lues ? `${nombre(a.lues)} lignes lues…` : ETAPES[a.etape]) : 'Connexion au serveur…');

/** À la place d’un écran encore vide : l’avancement, l’erreur, ou ce qu’on lui donne à montrer sinon. */
export function Chargement({ repli }: { repli: ReactNode }) {
  const { sources, active } = useSources();
  const suivi = useCatalogues((e) => e.suivi);
  const concernees = sources.filter((s) => active === TOUTES || s.id === active);
  const enCours = concernees.find((s) => suivi[s.id]?.phase === 'chargement');
  if (enCours) return <Attente tourne titre={`On prépare ${enCours.nom}`} detail={direAvancee(suivi[enCours.id]?.avancee)} />;
  const ratee = concernees.find((s) => suivi[s.id]?.phase === 'erreur');
  if (ratee) return <Attente titre={`${ratee.nom} ne répond pas`} detail={suivi[ratee.id]?.erreur} action={{ nom: 'Réessayer', onPress: () => void actualiser(ratee) }} />;
  return repli;
}
