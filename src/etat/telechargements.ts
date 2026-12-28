/** Ce que l’utilisateur garde sur son iPhone. */
import { create } from 'zustand';
import { persist } from 'zustand/middleware';
import { retrouverVersion, signature, type Version } from '@/domaine/catalogue';
import { essais, luParApple, type Essai } from '@/domaine/lecture';
import { cle as cleReprise } from '@/domaine/reprise';
import type { Media } from '@/domaine/seance';
import { convient, creerTelechargements, mediaGarde, type Candidat, type Reponse, type Telechargement } from '@/domaine/telechargements';
import { adresseLocale, magasin } from './magasin';
import { usePreferences } from './preferences';
import { useSources } from './sources';
import { reglages } from './stockage';
import { AVEC_VLC } from './vlc';

export const useTelechargements = create<{ liste: Telechargement[] }>()(persist((): { liste: Telechargement[] } => ({ liste: [] }), { name: 'telechargements', storage: reglages() }));

const versionsDe = new Map<string, readonly Version[]>();
/** Donne les adresses d’un titre : branché par `medias`, qui connaît le catalogue. */
let chercherMedia: (cle: string) => Promise<Media | undefined> = () => Promise.resolve(undefined);
export const brancherMedias = (chercher: typeof chercherMedia) => void (chercherMedia = chercher);

/** La version voulue, puis les autres dans la même langue. */
async function candidats(cle: string, voulue: Version): Promise<Candidat[]> {
  const versions = versionsDe.get(cle) ?? (await chercherMedia(cle))?.versions ?? [];
  const choisie = retrouverVersion(versions, signature(voulue));
  const memes = versions.filter((v) => v === choisie || (v.langue === voulue.langue && v.pays === voulue.pays));
  const vues = new Set<string>();
  return essais(cle.startsWith('film:') ? 'film' : 'episode', memes, useSources.getState().sources, AVEC_VLC, choisie).flatMap((e) => {
    if (e.hls || !/^https?:/i.test(e.adresse) || vues.has(e.adresse)) return [];
    vues.add(e.adresse);
    return [{ adresse: e.adresse, ext: e.version.ext ?? 'mp4', entetes: e.entetes, version: e.version }];
  });
}

/** Demande les premiers octets : le serveur dit s’il donne ce fichier, et combien il pèse. */
async function sonder({ adresse, entetes }: Candidat): Promise<Reponse> {
  const arret = new AbortController();
  const minuterie = setTimeout(() => arret.abort(), 15_000);
  try {
    const r = await fetch(adresse, { signal: arret.signal, headers: { ...entetes, Range: 'bytes=0-1' } });
    const total = /\/(\d+)$/.exec(r.headers.get('content-range') ?? '')?.[1] ?? (r.status === 200 ? r.headers.get('content-length') : undefined);
    return { code: r.status, type: r.headers.get('content-type') ?? undefined, taille: Number(total) || undefined };
  } catch {
    return { code: 0 };
  } finally {
    clearTimeout(minuterie);
    arret.abort();
  }
}

export const telechargements = creerTelechargements({
  magasin,
  candidats,
  sonder,
  lire: () => useTelechargements.getState().liste,
  ecrire: (liste) => useTelechargements.setState({ liste }),
});
if (useTelechargements.persist.hasHydrated()) telechargements.ouvrir();
else useTelechargements.persist.onFinishHydration(() => telechargements.ouvrir());

/** Garde ce titre, dans la version qui serait lue. */
export function telecharger(m: Media, version: Version, affiche?: string) {
  versionsDe.set(m.cle, m.versions);
  telechargements.ajouter(m, version, affiche);
}

export const useTelechargement = (cle: string): Telechargement | undefined => useTelechargements((e) => e.liste.find((t) => t.cle === cle));

/** Le fichier déjà sur l’iPhone, avant toute adresse du fournisseur. */
export function essaisLocaux(m: Media, vlc: boolean): Essai[] {
  const t = useTelechargements.getState().liste.find((x) => x.cle === m.cle);
  if (!t || !convient(t, m.choisie)) return [];
  const essai: Omit<Essai, 'moteur'> = { adresse: adresseLocale(t.fichier), hls: false, version: retrouverVersion(m.versions, signature(t.version)) ?? t.version };
  return [...(luParApple(t.ext) ? [{ ...essai, moteur: 'apple' as const }] : []), ...(vlc ? [{ ...essai, moteur: 'vlc' as const }] : [])];
}

/** Un titre gardé, prêt à être lu sans connexion. */
export function mediaLocal(cle: string): Media | undefined {
  const { liste } = useTelechargements.getState();
  const t = liste.find((x) => x.cle === cle && x.etat === 'fini');
  const a = t && usePreferences.getState().avancements[cleReprise(t.repere)];
  return t && mediaGarde(t, liste, a && !a.vu ? a.position : 0);
}
