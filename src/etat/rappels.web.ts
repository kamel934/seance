/** Aperçu dans un navigateur : les rappels se cochent, sans notification. */
import type { Chaine } from '@/domaine/catalogue';
import type { Programme } from '@/domaine/xtream';
import { usePreferences } from './preferences';

export const cleRappel = (chaine: Pick<Chaine, 'id'>, programme: Pick<Programme, 'debut'>) => `${chaine.id}@${programme.debut}`;

export function basculerRappel(chaine: Chaine, programme: Programme): Promise<boolean> {
  const cle = cleRappel(chaine, programme);
  const { [cle]: programmee, ...autres } = usePreferences.getState().rappels;
  usePreferences.setState({ rappels: programmee ? autres : { ...autres, [cle]: 'web' } });
  return Promise.resolve(true);
}

export const ecouterRappels = (_ouvrir: (chaine: string) => void) => () => undefined;
