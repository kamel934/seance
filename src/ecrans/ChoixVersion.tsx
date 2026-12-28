import { Feuille } from '@/composants/Feuille';
import { Ligne } from '@/composants/Ligne';
import { decrireVersion, distinctes, type Version } from '@/domaine/catalogue';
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
  const choix = distinctes(versions).map((version) => ({ version, ...decrireVersion(version), format: version.ext?.toUpperCase() ?? '' }));
  // Quand seule la langue change, c’est elle qui compte.
  const memeImage = choix.every((c) => c.image === choix[0]?.image && c.langue);
  return (
    <Feuille ouverte={ouverte} titre="Version" detail={detail} onFermer={onFermer}>
      {choix.map(({ version, image, langue, format }, i) => {
        const jouable = lisible(genre, version);
        return (
          <Ligne
            key={i}
            nom={memeImage ? langue : image}
            detail={[memeImage ? '' : langue, format, jouable ? '' : 'dans la version complète de l’appli'].filter(Boolean).join(', ')}
            actif={version === actuelle}
            inactif={!jouable}
            onPress={() => {
              choisirVersion(cle, version);
              onFermer();
            }}
          />
        );
      })}
    </Feuille>
  );
}
