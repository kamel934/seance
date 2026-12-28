import { Feuille } from '@/composants/Feuille';
import { Ligne } from '@/composants/Ligne';
import { decrireVersion, distinctes, signature, type Version } from '@/domaine/catalogue';
import { choisirVersion, lisible, useVersion } from '@/etat/versions';

interface Props {
  ouverte: boolean;
  /** Titre concerné : « film:id » ou « serie:id ». */
  cle: string;
  genre: 'film' | 'episode';
  versions: Version[];
  detail: string;
  onFermer: () => void;
}

/** Langue et qualité, quand le même titre existe plusieurs fois chez le fournisseur. */
export function ChoixVersion({ ouverte, cle, genre, versions, detail, onFermer }: Props) {
  const actuelle = useVersion(cle, genre, versions);
  return (
    <Feuille ouverte={ouverte} titre="Version" detail={detail} onFermer={onFermer}>
      <LignesVersions
        versions={versions}
        actuelle={actuelle}
        jouable={(v) => lisible(genre, v)}
        onChoix={(v) => {
          choisirVersion(cle, v);
          onFermer();
        }}
      />
    </Feuille>
  );
}

interface PropsLignes {
  versions: Version[];
  actuelle?: Version;
  jouable: (v: Version) => boolean;
  onChoix: (v: Version) => void;
}

export function LignesVersions({ versions, actuelle, jouable, onChoix }: PropsLignes) {
  const choix = distinctes(versions).map((version) => ({ version, ...decrireVersion(version), format: version.ext?.toUpperCase() ?? '' }));
  // Quand seule la langue change, c’est elle qui compte.
  const memeImage = choix.every((c) => c.image === choix[0]?.image && c.langue);
  return choix.map(({ version, image, langue, format }) => {
    const lisible = jouable(version);
    return (
      <Ligne
        key={signature(version)}
        nom={memeImage ? langue : image}
        detail={[memeImage ? '' : langue, format, lisible ? '' : 'dans la version complète de l’appli'].filter(Boolean).join(', ')}
        actif={!!actuelle && signature(version) === signature(actuelle)}
        inactif={!lisible}
        onPress={() => onChoix(version)}
      />
    );
  });
}
