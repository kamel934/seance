import { useEffect, useRef, useState } from 'react';
import { ActivityIndicator, StyleSheet, View } from 'react-native';
import { Ligne } from '@/composants/Ligne';
import { Texte } from '@/composants/Texte';
import { ToucheAirPlay } from '@/composants/ToucheAirPlay';
import type { Media } from '@/domaine/seance';
import { lecteur, useLecteur } from '@/etat/lecteur';
import type { Appareil } from '@/domaine/tele';
import { AVEC_CHROMECAST, chromecast, ouOnEnEst, useAppareils, useChromecast } from '@/etat/tele';
import { couleurs } from '@/theme';

interface Props {
  /** Ce qu’il faut lancer sur la télé choisie. */
  cible?: Media;
  onIphone: () => void;
  /** Une télé vient d’être choisie. */
  onChoix?: () => void;
}

/** Où regarder : cet iPhone, un Chromecast ou une Apple TV. */
export function ChoixTele({ cible, onIphone, onChoix }: Props) {
  const connexion = useChromecast((e) => e.connexion);
  const relie = useChromecast((e) => e.appareil);
  const echec = useChromecast((e) => e.echec);
  const surTele = useLecteur((e) => e.surTele);
  const { appareils, cherche } = useAppareils();
  const relier = (a: Appareil) => {
    chromecast.connecter(a, cible && ouOnEnEst(cible));
    onChoix?.();
  };

  return (
    <View style={styles.liste}>
      {echec && (
        <Texte taille={15} ligne={21} couleur={couleurs.rougeTexte} style={styles.message} accessibilityLiveRegion="polite">
          {echec}. Vérifie que la télé est allumée, sur le même Wi-Fi que l’iPhone.
        </Texte>
      )}
      <View>
        <Ligne icone="phone" nom="Cet iPhone" actif={connexion === 'aucune' && !surTele} onPress={onIphone} />
        {surTele && <ToucheAirPlay />}
      </View>
      {relie && <Ligne icone="cast" nom={relie.nom} detail={connexion === 'faite' ? 'Chromecast' : 'Connexion…'} actif={connexion === 'faite'} droite={connexion === 'en cours' ? <ActivityIndicator color={couleurs.blanc} /> : undefined} onPress={() => relier(relie)} />}
      {appareils
        .filter((a) => a.id !== relie?.id)
        .map((a) => (
          <Ligne key={a.id} icone="cast" nom={a.nom} detail="Chromecast" onPress={() => relier(a)} />
        ))}
      {!appareils.length && !relie && (
        <Ligne
          icone="cast"
          nom="Chromecast"
          detail={!AVEC_CHROMECAST ? 'Dans la version complète de l’appli' : cherche ? 'Recherche sur ton Wi-Fi…' : 'Aucun trouvé. Vérifie qu’il est allumé, sur le même Wi-Fi.'}
          droite={cherche ? <ActivityIndicator color={couleurs.blanc} /> : undefined}
          inactif
        />
      )}
      <AirPlay cible={cible} onChoix={onChoix} />
    </View>
  );
}

/** Temps laissé à la télé pour prendre l’image, une fois la vidéo lancée. */
const PATIENCE = 4_000;
const PATIENCE_TOTALE = 20_000;

function AirPlay({ cible, onChoix }: Pick<Props, 'cible' | 'onChoix'>) {
  const surTele = useLecteur((e) => e.surTele);
  const parVlc = useLecteur((e) => e.essai?.moteur === 'vlc');
  const panne = useLecteur((e) => (e.media?.airplay ? e.panne : undefined));
  const [attend, setAttend] = useState(false);
  const ronde = useRef<ReturnType<typeof setInterval>>(undefined);
  /** La vidéo n’a été lancée que pour AirPlay : si aucune télé ne la prend, on l’arrête. */
  const lancee = useRef(false);
  const cesser = () => {
    clearInterval(ronde.current);
    setAttend(false);
  };
  useEffect(() => () => clearInterval(ronde.current), []);

  const ouvrir = () => {
    cesser();
    // AirPlay n’envoie que ce qui est déjà en train de passer.
    lancee.current = !!cible && useLecteur.getState().media?.cle !== cible.cle;
    if (lancee.current && cible) lecteur.ouvrir({ ...ouOnEnEst(cible), airplay: true }, { muet: true });
  };
  const surveiller = () => {
    const debut = Date.now();
    let prete = 0;
    setAttend(!!useLecteur.getState().media);
    clearInterval(ronde.current);
    ronde.current = setInterval(() => {
      const e = useLecteur.getState();
      const t = Date.now();
      if (e.phase === 'lecture') prete ||= t;
      if (e.surTele) {
        lecteur.couperSon(false);
        if (useChromecast.getState().connexion !== 'aucune') chromecast.quitter();
        onChoix?.();
        return cesser();
      }
      if (e.phase === 'panne' || !e.media) return cesser();
      if ((!prete || t - prete < PATIENCE) && t - debut < PATIENCE_TOTALE) return;
      cesser();
      if (lancee.current) lecteur.fermer();
    }, 250);
  };

  const detail = panne ? panne.detail : parVlc ? 'Pas pour ce format. Utilise « Recopie de l’écran » dans le centre de contrôle.' : attend ? 'Connexion…' : 'Ouvre la liste de l’iPhone';
  return (
    <View>
      <Ligne icone="airplay" nom="Apple TV et AirPlay" detail={detail} actif={surTele} inactif={parVlc} droite={attend ? <ActivityIndicator color={couleurs.blanc} /> : undefined} />
      {!parVlc && <ToucheAirPlay onOuvrir={ouvrir} onFermer={surveiller} />}
    </View>
  );
}

const styles = StyleSheet.create({
  liste: { gap: 4 },
  message: { marginHorizontal: 14, marginBottom: 8 },
});
