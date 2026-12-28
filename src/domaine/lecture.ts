/** De quoi lancer une vidéo : quelle adresse demander, et avec quel lecteur. */
import type { Version } from './catalogue';
import type { AccesXtream, Source } from './source';
import type { Programme } from './xtream';

export type GenreVideo = 'direct' | 'film' | 'episode';
/** Le lecteur d’Apple gère AirPlay et l’image dans l’image ; VLC lit tous les formats. */
export type Moteur = 'apple' | 'vlc';

export interface Essai {
  adresse: string;
  moteur: Moteur;
  hls: boolean;
  entetes?: Record<string, string>;
  version: Version;
}

const LUS_PAR_APPLE = new Set(['mp4', 'm4v', 'mov', 'm3u8', 'mp3', 'aac']);
export const luParApple = (ext: string): boolean => LUS_PAR_APPLE.has(ext);
const DOSSIER: Record<GenreVideo, string> = { direct: 'live', film: 'movie', episode: 'series' };

const acces = (a: AccesXtream) => `${encodeURIComponent(a.utilisateur)}/${encodeURIComponent(a.motDePasse)}`;
const adresseXtream = (a: AccesXtream, genre: GenreVideo, flux: string, ext: string) => `${a.serveur}/${DOSSIER[genre]}/${acces(a)}/${flux}.${ext}`;

/** « http://serveur/moi/secret/42.ts » vient d’un serveur Xtream : le même direct existe en HLS. */
const COMME_XTREAM = /^(https?:\/\/[^/]+)\/(?:live\/)?([^/?]+)\/([^/?]+)\/(\d+)(?:\.ts)?$/i;

function essaisDe(genre: GenreVideo, version: Version, source: Source, vlc: boolean): Essai[] {
  const essai = (adresse: string, moteur: Moteur, hls: boolean): Essai => ({ adresse, moteur, hls, version, ...(version.entetes ? { entetes: version.entetes } : {}) });
  const liste: Essai[] = [];
  const { acces: a } = source;

  if (version.flux && a.genre === 'xtream') {
    if (genre === 'direct') {
      const hls = essai(adresseXtream(a, genre, version.flux, 'm3u8'), 'apple', true);
      const brut = essai(adresseXtream(a, genre, version.flux, 'ts'), 'vlc', false);
      liste.push(...(source.hls === false ? [brut, hls] : [hls, brut]));
    } else {
      const ext = version.ext ?? 'mp4';
      const adresse = adresseXtream(a, genre, version.flux, ext);
      if (LUS_PAR_APPLE.has(ext)) liste.push(essai(adresse, 'apple', ext === 'm3u8'));
      liste.push(essai(adresse, 'vlc', false));
    }
  } else if (version.adresse) {
    const { adresse, ext } = version;
    const web = /^https?:/i.test(adresse);
    const x = genre === 'direct' ? COMME_XTREAM.exec(adresse) : null;
    if (x) liste.push(essai(`${x[1]}/live/${x[2]}/${x[3]}/${x[4]}.m3u8`, 'apple', true));
    else if (web && (ext ? LUS_PAR_APPLE.has(ext) : genre === 'direct')) liste.push(essai(adresse, 'apple', !ext || ext === 'm3u8'));
    liste.push(essai(adresse, 'vlc', false));
  }
  return vlc ? liste : liste.filter((e) => e.moteur === 'apple');
}

/** Tout ce qu’il est raisonnable d’essayer, dans l’ordre ; vide si rien n’est lisible ici. */
export function essais(genre: GenreVideo, versions: Version[], sources: Source[], vlc: boolean, choisie?: Version): Essai[] {
  const ordre = choisie ? [choisie, ...versions.filter((v) => v !== choisie)] : versions;
  return ordre.flatMap((v) => {
    const s = sources.find((x) => x.id === v.source);
    return s ? essaisDe(genre, v, s, vlc) : [];
  });
}

export interface EssaiTele {
  adresse: string;
  /** Type MIME. */
  type: string;
}

/** Ce que les Chromecast savent lire. */
const TYPES: Record<string, string> = { mp4: 'video/mp4', m4v: 'video/mp4', mov: 'video/mp4', mkv: 'video/x-matroska', webm: 'video/webm' };
const HLS = 'application/x-mpegurl';

const parle = (v: Version) => v.langue ?? (v.pays === 'FR' ? 'VF' : v.pays);

/** Adresses à donner à un Chromecast : la version choisie, puis la même langue, et à langue égale les formats les plus sûrs, HLS et MP4. */
export function essaisTele(m: { genre: GenreVideo | 'rejeu'; versions: Version[]; choisie?: Version; adresse?: string }, sources: Source[]): EssaiTele[] {
  if (m.adresse) return [{ adresse: m.adresse, type: HLS }];
  if (m.genre === 'rejeu') return [];
  const voulue = m.choisie ?? m.versions[0];
  const rang = (e: Essai) => (e.version === m.choisie ? 0 : voulue && parle(e.version) === parle(voulue) ? 1 : 3) + (e.moteur === 'apple' || e.version === m.choisie ? 0 : 1);
  const tous = essais(m.genre, m.versions, sources, true, m.choisie).filter((e) => /^https?:/i.test(e.adresse) && URL.canParse(e.adresse));
  const vus = new Map<string, string>();
  for (const e of tous.sort((a, b) => rang(a) - rang(b))) {
    const ext = /\.(\w{2,4})(?:\?|$)/.exec(new URL(e.adresse).pathname)?.[1]?.toLowerCase() ?? '';
    const type = e.hls ? HLS : TYPES[ext];
    if (type && !vus.has(e.adresse)) vus.set(e.adresse, type);
  }
  return [...vus].map(([adresse, type]) => ({ adresse, type }));
}

/** Programme passé, chez un fournisseur qui garde ses chaînes quelques jours. */
export function adresseRejeu(source: Source, flux: string, p: Programme): string | undefined {
  const m = /^(\d{4}-\d\d-\d\d) (\d\d):(\d\d)/.exec(p.rejeu ?? '');
  if (!m || source.acces.genre !== 'xtream') return undefined;
  const minutes = Math.round((p.fin - p.debut) / 60_000);
  return `${source.acces.serveur}/timeshift/${acces(source.acces)}/${minutes}/${m[1]}:${m[2]}-${m[3]}/${flux}.m3u8`;
}

interface Arret {
  direct: boolean;
  /** Cet essai a déjà montré de l’image. */
  aLu: boolean;
  reprises: number;
  rang: number;
  nombre: number;
}

/**
 * Que faire quand la vidéo s’arrête sur une erreur ? Un flux qui marchait revient souvent de lui-même :
 * on le relance, de moins en moins vite. Sinon on passe à l’essai suivant. `undefined` : il n’y en a plus.
 */
export function apresErreur({ direct, aLu, reprises, rang, nombre }: Arret): { rang: number; reprises: number; attente: number } | undefined {
  if (aLu && reprises < (direct ? 5 : 2)) return { rang, reprises: reprises + 1, attente: 500 * 2 ** reprises };
  return rang + 1 < nombre ? { rang: rang + 1, reprises: 0, attente: 0 } : undefined;
}

const LANGUES_PISTES: [RegExp, string][] = [
  [/^(?:fr|fre|fra)$/, 'Français'],
  [/^(?:en|eng)$/, 'Anglais'],
  [/^(?:ar|ara)$/, 'Arabe'],
  [/^(?:es|spa)$/, 'Espagnol'],
  [/^(?:de|ger|deu)$/, 'Allemand'],
  [/^(?:it|ita)$/, 'Italien'],
  [/^(?:pt|por)$/, 'Portugais'],
  [/^(?:nl|dut|nld)$/, 'Néerlandais'],
  [/^(?:tr|tur)$/, 'Turc'],
  [/^(?:ru|rus)$/, 'Russe'],
  [/^(?:pl|pol)$/, 'Polonais'],
  [/^(?:ja|jpn)$/, 'Japonais'],
  [/^(?:ko|kor)$/, 'Coréen'],
  [/^(?:zh|chi|zho)$/, 'Chinois'],
  [/^(?:hi|hin)$/, 'Hindi'],
  [/^(?:ro|rum|ron)$/, 'Roumain'],
  [/^(?:el|gre|ell)$/, 'Grec'],
  [/^(?:he|heb)$/, 'Hébreu'],
  [/^(?:sv|swe)$/, 'Suédois'],
  [/^(?:da|dan)$/, 'Danois'],
  [/^(?:no|nor|nb|nob)$/, 'Norvégien'],
  [/^(?:fi|fin)$/, 'Finnois'],
  [/^(?:cs|cze|ces)$/, 'Tchèque'],
  [/^(?:hu|hun)$/, 'Hongrois'],
];
/** Noms que les fichiers répètent en anglais ou en code, sans rien apprendre de plus. */
const REPETE = /^(?:[a-z]{2,3}|french|english|arabic|spanish|german|italian|portuguese|dutch|turkish|russian|polish|japanese|korean|chinese|hindi|romanian|greek|hebrew|swedish|danish|norwegian|finnish|czech|hungarian|fran[cç]ais|anglais|arabe|espagnol|allemand|italien|portugais|n[ée]erlandais|turc|russe|polonais|japonais|unknown|undefined|track ?\d*|piste ?\d*)(?: ?\([a-z -]+\))?$/i;

/** Nom d’une piste audio ou de sous-titres : « Français », « Français, VFF Atmos », « Piste 3 ». */
export function nomLangue(code: string, nom: string, numero: number): string {
  const court = code.toLowerCase().split(/[-_]/)[0] ?? '';
  const langue = LANGUES_PISTES.find(([r]) => r.test(court))?.[1];
  const precision = nom.trim() && !REPETE.test(nom.trim()) ? nom.trim() : '';
  return [langue, precision].filter(Boolean).join(', ') || nom.trim() || `Piste ${numero}`;
}

/** Vrai si une piste est dans la langue voulue, quelle que soit la façon d’écrire son code. */
export function dansLaLangue(code: string, voulue: string): boolean {
  const court = (c: string) => c.toLowerCase().split(/[-_]/)[0] ?? '';
  const nom = (c: string) => LANGUES_PISTES.find(([r]) => r.test(court(c)))?.[1];
  return court(code) === court(voulue) || (!!nom(code) && nom(code) === nom(voulue));
}

/** « 1080p » : la largeur compte, car beaucoup de films sont moins hauts que leur format. */
export function nomDefinition({ largeur, hauteur }: { largeur: number; hauteur: number }): string {
  const large = Math.max(largeur, (hauteur * 16) / 9);
  if (large >= 3200) return '4K';
  const norme = [1440, 1080, 720, 576, 480, 360].find((h) => large >= ((h * 16) / 9) * 0.9);
  return `${norme ?? hauteur}p`;
}

export interface Panne {
  titre: string;
  detail: string;
  /** Réessayer n’y changera rien. */
  definitive?: boolean;
}

const SUJET: Record<GenreVideo | 'rejeu', { ce: string; parti: string }> = {
  direct: { ce: 'Cette chaîne', parti: 'Cette chaîne n’émet pas en ce moment' },
  film: { ce: 'Ce film', parti: 'Ce film n’est plus sur le serveur' },
  episode: { ce: 'Cet épisode', parti: 'Cet épisode n’est plus sur le serveur' },
  rejeu: { ce: 'Ce programme', parti: 'Ce programme n’est plus à revoir' },
};

/**
 * Pourquoi la vidéo ne démarre pas. `code` : réponse du serveur, 0 s’il se tait.
 * `format` : rien n’a pu être essayé, car ce lecteur ne connaît pas ce format.
 */
export function direPanne(genre: GenreVideo | 'rejeu', { code, format, airplay }: { code?: number; format?: string; airplay?: boolean }): Panne {
  const { ce, parti } = SUJET[genre];
  if (format) return { titre: `${genre === 'direct' ? 'Flux' : 'Fichier'} ${format.toUpperCase()}`, detail: airplay ? 'AirPlay ne sait pas envoyer ce format. Regarde sur l’iPhone, ou utilise « Recopie de l’écran » dans le centre de contrôle.' : 'Expo Go ne sait pas lire ce format. La version complète de l’appli le lira.', definitive: true };
  if (code === undefined) return { titre: `${ce} n’est plus disponible`, detail: `La source qui ${genre === 'direct' ? 'la' : 'le'} proposait a été retirée ou a changé.`, definitive: true };
  if (code === 0) return { titre: 'Le serveur ne répond pas', detail: 'Vérifie ta connexion, puis réessaie.' };
  if (code === 404 || code === 410) return { titre: parti, detail: genre === 'direct' ? 'Essaie une autre chaîne, ou réessaie plus tard.' : 'Le fournisseur l’a peut-être remplacé : actualise ta source dans les réglages.' };
  if (code >= 500) return { titre: genre === 'direct' ? parti : 'Le serveur a un problème', detail: 'Réessaie dans quelques minutes.' };
  if (code >= 400) return { titre: 'Le serveur refuse la lecture', detail: 'Ton abonnement est peut-être déjà utilisé sur un autre appareil. Ferme l’autre lecture, puis réessaie.' };
  return { titre: `${ce} n’est pas lisible sur l’iPhone`, detail: 'Le serveur répond, mais l’image n’arrive pas.' };
}

const CE_QUE: Record<GenreVideo | 'rejeu', { ce: string; le: string }> = {
  direct: { ce: 'cette chaîne', le: 'la' },
  film: { ce: 'ce film', le: 'le' },
  episode: { ce: 'cet épisode', le: 'le' },
  rejeu: { ce: 'ce programme', le: 'le' },
};

/** Explique pourquoi la télé ne montre rien. `lisible` : au moins une adresse a pu être essayée. */
export function direPanneTele(genre: GenreVideo | 'rejeu', lisible: boolean): Panne {
  const { ce, le } = CE_QUE[genre];
  if (lisible) return { titre: `La télé n’a pas réussi à lire ${ce}`, detail: `Réessaie, ou regarde-${le} sur l’iPhone.` };
  return { titre: `Les Chromecast ne savent pas lire ${ce}`, detail: `Son format n’est pas prévu pour la télé. Regarde-${le} sur l’iPhone.`, definitive: true };
}
