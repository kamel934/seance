import { retrouverVersion, signature, type Version } from '@/domaine/catalogue';
import { essais, type GenreVideo } from '@/domaine/lecture';
import type { Media } from '@/domaine/seance';
import { usePreferences } from './preferences';
import { useSources } from './sources';
import { AVEC_VLC } from './vlc';

export const choisirVersion = (cle: string, version: Version) => usePreferences.setState((e) => ({ versions: { ...e.versions, [cle]: signature(version) } }));

/** Sous quel nom retenir la version d’une vidéo : la même pour toute une série. */
export const cleVersion = (m: Media): string => (m.genre === 'episode' && m.repere ? `serie:${m.repere.id}` : m.cle);

/** Version choisie à la main pour un titre, si elle existe encore. */
export const versionChoisie = (cle: string, versions: readonly Version[]): Version | undefined => retrouverVersion(versions, usePreferences.getState().versions[cle]);

/** Sans VLC, l’iPhone ne lit que les formats d’Apple. */
export const lisible = (genre: GenreVideo, version: Version): boolean => essais(genre, [version], useSources.getState().sources, AVEC_VLC).length > 0;

/** Celle qui sera lue : la version choisie, ou la meilleure que l’iPhone sait lire. */
export function useVersion(cle: string, genre: GenreVideo, versions: readonly Version[]): Version | undefined {
  const choix = usePreferences((e) => e.versions[cle]);
  return retrouverVersion(versions, choix) ?? versions.find((v) => lisible(genre, v)) ?? versions[0];
}
