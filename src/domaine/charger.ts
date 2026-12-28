/** D’une source au catalogue affiché, et des adresses de guide aux programmes. */
import { Gunzip } from 'fflate';
import { construireCatalogue, type Brut, type Catalogue, type Respirer } from './catalogue';
import { LecteurM3U } from './m3u';
import { Decodeur, ErreurSource, telecharger, type Options } from './reseau';
import { xtreamDepuisLien, type Acces, type Source } from './source';
import { connecter, telechargerXtream, type Compte, type Programme } from './xtream';
import { LecteurXMLTV, type Fenetre } from './xmltv';

export interface Avancee {
  etape: 'chaines' | 'films' | 'series' | 'liste' | 'rangement';
  /** Entrées déjà lues, pour une liste M3U. */
  lues?: number;
}

export interface OptionsChargement extends Options {
  avancer?: (a: Avancee) => void;
  respirer?: Respirer;
  lireFichier?: (chemin: string) => Promise<string>;
}

/** Reconnaît une liste M3U à ses premiers caractères. */
const estListe = (debut: string) => /^\ufeff?\s*(?:#EXT|#PLAYLIST|[a-z]+:\/\/)/i.test(debut);

/** Essaie les accès saisis. Rend l’accès à garder : un lien M3U de fournisseur devient un accès Xtream. */
export async function verifier(acces: Acces, options?: Options): Promise<{ acces: Acces } & Partial<Compte>> {
  if (acces.genre === 'xtream') return { acces, ...(await connecter(acces, options)) };
  if (acces.genre === 'fichier') return { acces };
  const x = xtreamDepuisLien(acces.lien);
  if (x) {
    try {
      return { acces: x, ...(await connecter(x, options)) };
    } catch (e) {
      if (options?.signal?.aborted || (e instanceof ErreurSource && (e.code === 'identifiants' || e.code === 'expire'))) throw e;
    }
  }
  const decodeur = new Decodeur();
  let debut = '';
  const assez = new Error('assez');
  await recevoirTexte(acces.lien, { delai: 60_000, ...options }, (octets) => {
    debut += decodeur.decoder(octets);
    if (debut.length > 200) throw assez;
  }).catch((e: unknown) => {
    if (e !== assez) throw e;
  });
  if (!estListe(debut)) throw new ErreurSource('illisible');
  return { acces };
}

/** De quoi reconnaître une liste : un premier paquet peut s’arrêter au milieu d’un mot. */
const ASSEZ = 64;

async function telechargerM3U(lien: string, { avancer, respirer, ...options }: OptionsChargement): Promise<Brut> {
  const lecteur = new LecteurM3U();
  const decodeur = new Decodeur();
  let debut: string | undefined = '';
  const pousser = (morceau: string, fini: boolean) => {
    if (debut === undefined) return lecteur.pousser(morceau);
    debut += morceau;
    if (!fini && debut.trimStart().length < ASSEZ) return;
    if (debut.trim() && !estListe(debut)) throw new ErreurSource('illisible');
    lecteur.pousser(debut);
    debut = undefined;
  };
  await recevoirTexte(lien, { delai: 120_000, ...options }, async (octets) => {
    pousser(decodeur.decoder(octets), false);
    avancer?.({ etape: 'liste', lues: lecteur.lues });
    await respirer?.();
  });
  pousser(decodeur.fin(), true);
  return lecteur.terminer();
}

/** Télécharge un fichier texte, décompressé s’il est en gzip. */
async function recevoirTexte(adresse: string, options: Options, recevoir: (octets: Uint8Array) => void | Promise<void>): Promise<void> {
  let gunzip: Gunzip | undefined;
  let premier = true;
  let sortis: Uint8Array[] = [];
  await telecharger(adresse, options, async (octets) => {
    if (premier) {
      premier = false;
      if (octets[0] === 0x1f && octets[1] === 0x8b) gunzip = new Gunzip((o) => void sortis.push(o));
    }
    if (!gunzip) return recevoir(octets);
    gunzip.push(octets);
    const prets = sortis;
    sortis = [];
    for (const o of prets) await recevoir(o);
  });
  if (gunzip) {
    gunzip.push(new Uint8Array(0), true);
    for (const o of sortis) await recevoir(o);
  }
}

export async function chargerSource(source: Source, options: OptionsChargement = {}): Promise<Catalogue> {
  const { avancer, respirer, lireFichier } = options;
  const { acces } = source;
  let brut: Brut;
  if (acces.genre === 'xtream') brut = await telechargerXtream(acces, { ...options, avancer: (etape) => avancer?.({ etape }) });
  else if (acces.genre === 'm3u') brut = await telechargerM3U(acces.lien, options);
  else if (lireFichier) {
    const lecteur = new LecteurM3U();
    lecteur.pousser(await lireFichier(acces.chemin));
    brut = lecteur.terminer();
  } else throw new ErreurSource('vide');

  if (acces.genre !== 'xtream' && acces.guide) brut.guides = [...new Set([acces.guide, ...brut.guides])];
  if (!brut.chaines.length && !brut.films.length && !brut.series.length) throw new ErreurSource('vide');
  avancer?.({ etape: 'rangement' });
  return construireCatalogue(brut, source.id, respirer);
}

/** Lit un ou plusieurs guides XMLTV ; un guide en panne n’empêche pas de lire les autres. */
export async function chargerGuide(adresses: string[], chaines: { id: string; epg?: string; nom: string }[], fenetre: Fenetre, { respirer, ...options }: Options & { respirer?: Respirer } = {}): Promise<Record<string, Programme[]>> {
  const guide: Record<string, Programme[]> = {};
  for (const adresse of adresses) {
    try {
      const lecteur = new LecteurXMLTV(chaines, fenetre);
      const texte = new Decodeur();
      await recevoirTexte(adresse, { delai: 60_000, ...options }, async (octets) => {
        lecteur.pousser(texte.decoder(octets));
        await respirer?.();
      });
      lecteur.pousser(texte.fin());
      for (const [id, programmes] of Object.entries(lecteur.terminer())) guide[id] ??= programmes;
    } catch (e) {
      if (options.signal?.aborted) throw e;
    }
  }
  return guide;
}
