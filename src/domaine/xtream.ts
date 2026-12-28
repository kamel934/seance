/** Client des serveurs « Xtream Codes ». Leurs réponses sont peu fiables : tout champ peut manquer ou changer de type. */
import { brutVide, type Brut, type Genre } from './catalogue';
import { demanderJson, ErreurSource, type Options } from './reseau';
import type { AccesXtream } from './source';
import { lireTitre, plat } from './titres';

type Objet = Record<string, unknown>;

const objet = (x: unknown): Objet => (x && typeof x === 'object' && !Array.isArray(x) ? (x as Objet) : {});
const liste = (x: unknown): Objet[] => (Array.isArray(x) ? x : x && typeof x === 'object' ? Object.values(x) : []).filter((y): y is Objet => !!y && typeof y === 'object');
const texte = (x: unknown): string | undefined => {
  const s = typeof x === 'string' ? x.trim() : typeof x === 'number' ? String(x) : '';
  return s && s !== 'null' && s !== 'N/A' ? s : undefined;
};
const nombre = (x: unknown): number | undefined => {
  const n = typeof x === 'number' ? x : typeof x === 'string' && x.trim() ? Number(x.replace(',', '.')) : NaN;
  return Number.isFinite(n) ? n : undefined;
};
const positif = (x: unknown) => {
  const n = nombre(x);
  return n && n > 0 ? n : undefined;
};
const image = (x: unknown): string | undefined => {
  const s = texte(x);
  return s && /^https?:\/\//i.test(s) ? s : undefined;
};
const noteSur10 = (x: unknown) => {
  const n = positif(x);
  return n && n <= 10 ? Math.round(n * 10) / 10 : undefined;
};
const annee = (x: unknown) => {
  const m = /(?:19|20)\d\d/.exec(texte(x) ?? '');
  return m ? Number(m[0]) : undefined;
};
const genres = (x: unknown) => {
  const l = (texte(x) ?? '').split(/\s*[,/|;]\s*/).filter(Boolean);
  return l.length ? l : undefined;
};

/** Enlève les champs vides, pour qu’une fiche incomplète n’efface rien. */
function sansVides<T extends object>(o: T): T {
  for (const k of Object.keys(o) as (keyof T)[]) if (o[k] === undefined) delete o[k];
  return o;
}

const requete = (a: AccesXtream, action?: string, plus = '') =>
  `${a.serveur}/player_api.php?username=${encodeURIComponent(a.utilisateur)}&password=${encodeURIComponent(a.motDePasse)}${action ? `&action=${action}` : ''}${plus}`;

export interface Compte {
  fin?: number;
  connexions?: number;
  /** Le direct est proposé en HLS, le format que l’iPhone lit seul. */
  hls: boolean;
}

export async function connecter(acces: AccesXtream, options?: Options): Promise<Compte> {
  const reponse = objet(await demanderJson(requete(acces), options));
  const u = objet(reponse.user_info);
  if (!Object.keys(u).length) throw new ErreurSource('illisible');
  if (nombre(u.auth) === 0) throw new ErreurSource('identifiants');
  const fin = positif(u.exp_date);
  const statut = (texte(u.status) ?? 'Active').toLowerCase();
  if (statut === 'expired' || (fin && fin * 1000 < Date.now())) throw new ErreurSource('expire');
  if (statut === 'banned' || statut === 'disabled') throw new ErreurSource('refuse');
  const formats = Array.isArray(u.allowed_output_formats) ? u.allowed_output_formats : [];
  return sansVides({ fin: fin && fin * 1000, connexions: positif(u.max_connections), hls: !formats.length || formats.includes('m3u8') });
}

export type Etape = 'chaines' | 'films' | 'series';

/** Télécharge les trois catalogues. Une liste en panne n’empêche pas les autres d’arriver. */
export async function telechargerXtream(acces: AccesXtream, options: Options & { avancer?: (etape: Etape) => void } = {}): Promise<Brut> {
  const brut = brutVide();
  let panne: unknown;
  const manques = new Set<Genre>();
  const lire = async (action: string, genre: Genre): Promise<Objet[]> => {
    try {
      return liste(await demanderJson(requete(acces, action), { delai: 90_000, ...options }));
    } catch (e) {
      if (options.signal?.aborted) throw e;
      panne ??= e;
      manques.add(genre);
      return [];
    }
  };
  const categories = async (action: string, genre: Genre) => {
    for (const c of await lire(action, genre)) {
      const cle = texte(c.category_id);
      const nom = texte(c.category_name);
      if (cle && nom) brut.categories.push({ genre, cle, nom });
    }
  };
  const cles = (x: Objet) => {
    const toutes = [texte(x.category_id), ...(Array.isArray(x.category_ids) ? x.category_ids.map(texte) : [])].filter((c): c is string => !!c);
    return toutes.length > 1 ? [...new Set(toutes)] : toutes;
  };
  const adulte = (x: Objet) => nombre(x.is_adult) === 1 || undefined;

  options.avancer?.('chaines');
  await categories('get_live_categories', 'direct');
  for (const x of await lire('get_live_streams', 'direct')) {
    const flux = texte(x.stream_id);
    const nom = texte(x.name);
    if (!flux || !nom) continue;
    brut.chaines.push({ nom, numero: nombre(x.num), logo: image(x.stream_icon), epg: texte(x.epg_channel_id), rejeu: nombre(x.tv_archive) ? positif(x.tv_archive_duration) : undefined, categories: cles(x), adulte: adulte(x), acces: { flux } });
  }

  options.avancer?.('films');
  await categories('get_vod_categories', 'films');
  for (const x of await lire('get_vod_streams', 'films')) {
    const flux = texte(x.stream_id);
    const nom = texte(x.name) ?? texte(x.title);
    if (!flux || !nom) continue;
    brut.films.push({ nom, annee: annee(x.year), affiche: image(x.stream_icon), note: noteSur10(x.rating), ajout: (nombre(x.added) ?? 0) * 1000, categories: cles(x), tmdb: positif(x.tmdb ?? x.tmdb_id) ? texte(x.tmdb ?? x.tmdb_id) : undefined, adulte: adulte(x), acces: { flux, ext: texte(x.container_extension)?.toLowerCase() } });
  }

  options.avancer?.('series');
  await categories('get_series_categories', 'series');
  for (const x of await lire('get_series', 'series')) {
    const flux = texte(x.series_id);
    const nom = texte(x.name) ?? texte(x.title);
    if (!flux || !nom) continue;
    const fonds = Array.isArray(x.backdrop_path) ? x.backdrop_path : [x.backdrop_path];
    brut.series.push({ nom, annee: annee(x.year ?? x.releaseDate ?? x.release_date), affiche: image(x.cover), fond: image(fonds[0]), resume: texte(x.plot), genres: genres(x.genre), note: noteSur10(x.rating), ajout: (nombre(x.last_modified) ?? 0) * 1000, categories: cles(x), tmdb: positif(x.tmdb ?? x.tmdb_id) ? texte(x.tmdb ?? x.tmdb_id) : undefined, adulte: adulte(x), acces: { flux } });
  }

  if (!brut.chaines.length && !brut.films.length && !brut.series.length) throw panne ?? new ErreurSource('vide');
  if (manques.size) brut.manques = [...manques];
  return brut;
}

// ─── Fiches ──────────────────────────────────────────────────────────────────

export interface Fiche {
  resume?: string;
  /** En secondes. */
  duree?: number;
  realisation?: string;
  avec?: string;
  genres?: string[];
  fond?: string;
  affiche?: string;
  /** Identifiant YouTube. */
  bandeAnnonce?: string;
  note?: number;
}

export interface EpisodeFiche {
  flux: string;
  ext?: string;
  saison: number;
  numero: number;
  titre?: string;
  resume?: string;
  image?: string;
  duree?: number;
}

export interface FicheSerie extends Fiche {
  episodes: EpisodeFiche[];
}

function duree(i: Objet): number | undefined {
  const s = positif(i.duration_secs);
  if (s) return s;
  const m = /^(\d+):(\d\d):(\d\d)$/.exec(texte(i.duration) ?? '');
  const t = m ? Number(m[1]) * 3600 + Number(m[2]) * 60 + Number(m[3]) : (positif(i.episode_run_time) ?? positif(i.runtime) ?? 0) * 60;
  return t || undefined;
}

function lireFiche(i: Objet): Fiche {
  const fonds = Array.isArray(i.backdrop_path) ? i.backdrop_path : [i.backdrop_path];
  const video = texte(i.youtube_trailer);
  return sansVides({
    resume: texte(i.plot) ?? texte(i.description),
    duree: duree(i),
    realisation: texte(i.director),
    avec: texte(i.cast) ?? texte(i.actors),
    genres: genres(i.genre),
    fond: image(fonds[0]),
    affiche: image(i.movie_image) ?? image(i.cover_big) ?? image(i.cover),
    bandeAnnonce: video && (/(?:v=|youtu\.be\/|embed\/)([\w-]{11})/.exec(video)?.[1] ?? (/^[\w-]{11}$/.test(video) ? video : undefined)),
    note: noteSur10(i.rating),
  });
}

export async function ficheFilm(acces: AccesXtream, flux: string, options?: Options): Promise<Fiche> {
  const r = objet(await demanderJson(requete(acces, 'get_vod_info', `&vod_id=${encodeURIComponent(flux)}`), options));
  return lireFiche(objet(r.info));
}

/** « FR - Les Marées (2026) - S01E01 - Le retour » → « Le retour » ; rien quand il ne reste que le numéro. */
function titreEpisode(brut: string | undefined, serie: string): string | undefined {
  if (!brut) return undefined;
  const reste = brut.replace(/^.*?\bS\d{1,2}[\s._:-]*E\d{1,4}\b[\s._:|–—-]*/i, '').replace(/^(?:[ée]p(?:isode)?\.?)\s*\d+[\s._:|–—-]*/iu, '');
  const propre = reste === brut ? lireTitre(brut).titre : reste.trim();
  return plat(propre) && plat(propre) !== plat(serie) && !/^\d+$/.test(propre) ? propre : undefined;
}

export async function ficheSerie(acces: AccesXtream, flux: string, options?: Options): Promise<FicheSerie> {
  const r = objet(await demanderJson(requete(acces, 'get_series_info', `&series_id=${encodeURIComponent(flux)}`), { delai: 40_000, ...options }));
  const infos = objet(r.info);
  const serie = lireTitre(texte(infos.name) ?? '').titre;
  const episodes: EpisodeFiche[] = [];
  // « episodes » est tantôt un objet { "1": […] }, tantôt un tableau de tableaux.
  const groupes = r.episodes && typeof r.episodes === 'object' ? Object.entries(r.episodes) : [];
  for (const [saison, contenu] of groupes)
    for (const e of liste(contenu)) {
      const id = texte(e.id);
      if (!id) continue;
      const i = objet(e.info);
      episodes.push(
        sansVides({
          flux: id,
          ext: texte(e.container_extension)?.toLowerCase(),
          saison: nombre(e.season) ?? (Array.isArray(r.episodes) ? Number(saison) + 1 : nombre(saison) ?? 1),
          numero: nombre(e.episode_num) ?? episodes.length + 1,
          titre: titreEpisode(texte(e.title), serie),
          resume: texte(i.plot),
          image: image(i.movie_image) ?? image(i.cover_big),
          duree: duree(i),
        }),
      );
    }
  episodes.sort((a, b) => a.saison - b.saison || a.numero - b.numero);
  return { ...lireFiche(infos), episodes };
}

// ─── Guide TV ────────────────────────────────────────────────────────────────

export interface Programme {
  debut: number;
  fin: number;
  titre: string;
  resume?: string;
  /** Heure de début telle que le serveur l’écrit, pour revoir un programme passé. */
  rejeu?: string;
}

const utf8 = new TextDecoder('utf-8', { fatal: true });
/** Caractères qu’aucun titre ne contient : leur présence prouve que le texte n’était pas encodé. */
const ILLISIBLE = /[\0-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f\ufffd]/;

/** Titres et résumés arrivent en base64, mais certains serveurs n’encodent rien : « News » doit rester « News ». */
function base64(x: unknown): string | undefined {
  const s = texte(x);
  if (!s) return undefined;
  let lu: string;
  try {
    const octets = atob(s);
    try {
      lu = utf8.decode(Uint8Array.from(octets, (c) => c.charCodeAt(0)));
    } catch {
      if (s.length < 16) return s;
      lu = octets; // vieux serveurs : du Latin-1
    }
  } catch {
    return s;
  }
  return ILLISIBLE.test(lu) ? s : lu.trim() || undefined;
}

function lireProgrammes(reponse: unknown): Programme[] {
  const programmes: Programme[] = [];
  for (const p of liste(objet(reponse).epg_listings)) {
    const debut = positif(p.start_timestamp);
    const fin = positif(p.stop_timestamp);
    const titre = base64(p.title);
    if (debut && fin && fin > debut && titre) programmes.push(sansVides({ debut: debut * 1000, fin: fin * 1000, titre, resume: base64(p.description), rejeu: nombre(p.has_archive) ? texte(p.start) : undefined }));
  }
  return programmes.sort((a, b) => a.debut - b.debut);
}

/** Programme en cours et suivants. */
export async function guideCourt(acces: AccesXtream, flux: string, combien = 40, options?: Options): Promise<Programme[]> {
  return lireProgrammes(await demanderJson(requete(acces, 'get_short_epg', `&stream_id=${encodeURIComponent(flux)}&limit=${combien}`), { delai: 15_000, ...options }));
}

/** Tout ce que le serveur garde pour une chaîne, passé compris : c’est là que se trouvent les programmes à revoir. */
export async function guideComplet(acces: AccesXtream, flux: string, options?: Options): Promise<Programme[]> {
  return lireProgrammes(await demanderJson(requete(acces, 'get_simple_data_table', `&stream_id=${encodeURIComponent(flux)}`), { delai: 20_000, ...options }));
}
