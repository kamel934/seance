/** Chaînes favorites, à ajouter ou à retirer de partout. */
import * as Haptics from 'expo-haptics';
import type { Chaine } from '@/domaine/catalogue';
import { usePreferences } from './preferences';

export const useFavorite = (id: string | undefined): boolean => usePreferences((e) => !!id && e.chainesFavorites.includes(id));

export function basculerFavorite({ id }: Pick<Chaine, 'id'>) {
  Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Medium).catch(() => undefined);
  usePreferences.getState().basculerFavorite(id);
}
