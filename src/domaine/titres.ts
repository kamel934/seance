/**
 * Lecture des noms tels que les fournisseurs les écrivent.
 * « |FR| Titanic (1997) 4K » devient le film Titanic, 1997, en 4K, en français : les doublons se retrouvent
 * ensuite par leur clé, et l’écran n’affiche que le vrai titre.
 */
import { lirePays, nomPays } from './pays';

export type Qualite = '4K' | 'FHD' | 'HD' | 'SD' | 'CAM';
export type Langue = 'VF' | 'VOST' | 'VO' | 'MULTI';

interface Etiquettes {
  qualite?: Qualite;
  langue?: Langue;
  pays?: string;
  hdr?: boolean;
  /** Vidéo en H.265 : lue par l’iPhone, pas par tous les téléviseurs. */
  hevc?: boolean;
}

export interface TitreLu extends Etiquettes {
  titre: string;
  annee?: number;
  /** Identique pour toutes les écritures du même titre, sans l’année. */
  cle: string;
}

export interface ChaineLue extends Etiquettes {
  nom: string;
  cle: string;
  /** Ligne de décoration (« ##### SPORT ##### »), pas une vraie chaîne. */
  separateur: boolean;
}

export interface CategorieLue extends Etiquettes {
  nom: string;
  cle: string;
  adulte: boolean;
}

// ─── Comparaison ─────────────────────────────────────────────────────────────

const AUTRES_ALPHABETS = '\\u0370-\\u052f\\u0590-\\u06ff\\u0750-\\u077f\\u0900-\\u0e7f\\u1100-\\u11ff\\u3040-\\u30ff\\u3400-\\u9fff\\uac00-\\ud7af';
const PONCTUATION = new RegExp(`[^a-z0-9${AUTRES_ALPHABETS}]+`, 'g');

/** Texte sans accents, casse ni ponctuation, pour comparer et chercher. */
export function plat(texte: string): string {
  return texte
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/œ/g, 'oe')
    .replace(/æ/g, 'ae')
    .replace(/ß/g, 'ss')
    .replace(/²/g, '2')
    .replace(/³/g, '3')
    .replace(/½/g, ' 1 2 ')
    .replace(/&/g, ' et ')
    .replace(/\+/g, ' plus ')
    .replace(PONCTUATION, ' ')
    .replace(/ and /g, ' et ')
    .trim();
}

// ─── Étiquettes techniques ───────────────────────────────────────────────────

type Sens = { q?: Qualite; l?: Langue; hdr?: true; hevc?: true; /** peut aussi être un mot du titre */ faible?: true; /** mot courant : une étiquette seulement s’il est à part */ courant?: true };

const ETIQUETTES = new Map<string, Sens>();
const definir = (sens: Sens, ...mots: string[]) => mots.forEach((m) => ETIQUETTES.set(m, sens));
definir({ q: '4K' }, '4K', 'UHD', '2160P', '4K+', '4KUHD', '3840P');
definir({ q: 'FHD' }, 'FHD', '1080P', '1080', '1080I', 'FULLHD');
definir({ q: 'HD' }, 'HD', '720P', 'HDLIGHT', 'HDRIP', 'HDTV', 'HD+');
definir({ q: 'SD' }, 'SD', '480P', '576P', '360P', 'DVDRIP', 'LQ');
definir({ q: 'CAM' }, 'HDCAM', 'TELESYNC', 'DVDSCR');
definir({ q: 'CAM', faible: true }, 'CAM', 'TS', 'TC', 'SCREENER');
definir({ l: 'VF' }, 'VF', 'VFF', 'VFQ', 'VFI', 'VF2', 'TRUEFRENCH');
definir({ l: 'VOST' }, 'VOST', 'VOSTFR', 'VOSTF', 'SUBFRENCH', 'STFR', 'SUBFR');
definir({ l: 'MULTI' }, 'MULTI', 'MULTISUB', 'MULTISUBS');
definir({ l: 'VO', faible: true }, 'VO', 'VOENG');
definir({ hdr: true }, 'HDR', 'HDR10', 'HDR10+', 'DOLBYVISION');
definir({ hevc: true }, 'HEVC', 'H265', 'X265');
definir({}, 'H264', 'X264', 'AVC', 'AV1', '10BIT', '8BIT', 'WEBRIP', 'BLURAY', 'BDRIP', 'BRRIP', 'REMUX', 'AC3', 'EAC3', 'DDP5.1', 'DD5.1', 'DTS', 'AAC', 'ATMOS', '5.1', '7.1', '2.0', '50FPS', '60FPS', 'FPS', 'HQ', 'BACKUP', 'REPACK', 'PROPER');
definir({ faible: true }, 'VIP', 'ALT', 'EXTENDED', 'UNCUT', 'UNRATED', 'IMAX', 'EXCLU');
definir({ faible: true, courant: true }, 'RAW', 'WEB', 'NEW', 'DUAL', 'NOUVEAU', 'VOD', 'FILM', 'FILMS', 'MOVIE', 'MOVIES', 'SERIE', 'SERIES', 'TOP');
/** Plateformes écrites en préfixe : « NF - », « D+ - ». */
const PLATEFORMES = new Set(['NF', 'NETFLIX', 'AMZ', 'AMZN', 'D+', 'DSNP', 'A+', 'ATV+', 'P+', 'PMT+', 'HMAX', 'HBO', 'MAX', 'SKST', 'CR', 'HULU', 'OSN']);

function preparer(brut: string): string {
  let s = brut
    // Drapeaux : 🇫🇷 → FR|
    .replace(/([\u{1f1e6}-\u{1f1ff}])([\u{1f1e6}-\u{1f1ff}])/gu, (_, a: string, b: string) => ` ${lettreDrapeau(a)}${lettreDrapeau(b)}| `)
    // Petites capitales et exposants : ᴴᴰ → HD, ⁴ᴷ → 4K (² et ³ restent : « Alien³ »)
    .replace(/[\u02b0-\u02b8\u02e0-\u02e4\u1d2c-\u1d6a\u1d78\u1d9b-\u1dbf\u2070-\u209c\u2c7c\u2c7d]+/g, (m) => ` ${m.normalize('NFKD')} `)
    // Barres, puces, étoiles et pictogrammes servent tous de séparateurs
    .replace(/[\u2190-\u21ff\u2300-\u23ff\u2500-\u27bf\u2b00-\u2bff\u{1f000}-\u{1faff}¦•‖]+[\ufe0f\u200d]*/gu, '|')
    .replace(/[\u200b-\u200f\u2028-\u202e\u2060\ufeff\ufe0f]/g, '')
    .replace(/\s+/g, ' ')
    .trim();
  // Noms de fichiers : Le.Comte.de.Monte-Cristo.2024.1080p
  if (!s.includes(' ') && (s.match(/[._]/g)?.length ?? 0) >= 2) s = s.replace(/(?<!\d)[._]|[._](?!\d)|(?<=\d{4})[._]/g, ' ').trim();
  return s
    .replace(/\bfull[ -]?hd\b/gi, 'FHD')
    .replace(/\bultra[ -]?hd\b/gi, 'UHD')
    .replace(/\bdolby[ -]?vision\b/gi, 'DOLBYVISION')
    .replace(/\bdolby[ -]?atmos\b/gi, 'ATMOS')
    .replace(/\bvost[ -]fr\b/gi, 'VOSTFR')
    .replace(/\b(?:multi|dual)[ -]?(?:audio|subs?|lang(?:ues?|uages?)?)\b/gi, 'MULTI')
    .replace(/\bweb[ -]?(?:dl|rip)\b/gi, 'WEBRIP')
    .replace(/\bblu[ -]?ray\b/gi, 'BLURAY')
    .replace(/\bhd[ -]?(?:cam|ts|tc)\b/gi, 'HDCAM')
    .replace(/\bhd[ -]light\b/gi, 'HDLIGHT')
    .replace(/\b([hx])[. ]?(26[45])\b/gi, '$1$2');
}

const lettreDrapeau = (c: string) => String.fromCharCode((c.codePointAt(0) ?? 0) - 0x1f1e6 + 65);

/** Range une étiquette connue dans `vers` et dit si elle l’était. */
function ranger(mot: string, vers: Etiquettes, accepteFaible: boolean, accepteCourant = accepteFaible): boolean {
  const sens = ETIQUETTES.get(mot.toUpperCase());
  if (sens && (sens.courant ? accepteCourant : accepteFaible || !sens.faible)) {
    vers.qualite ??= sens.q;
    vers.langue ??= sens.l;
    if (sens.hdr) vers.hdr = true;
    if (sens.hevc) vers.hevc = true;
    return true;
  }
  return false;
}

/** Toutes les étiquettes d’un groupe (« 4K-FR », « FR 4K ») sont-elles connues ? Si oui, elles sont rangées. */
function rangerGroupe(groupe: string, vers: Etiquettes): boolean {
  const g = groupe.trim();
  if (PLATEFORMES.has(g.toUpperCase()) && g === g.toUpperCase()) return true;
  const mots = lirePays(g) || ETIQUETTES.has(g.toUpperCase()) ? [g] : g.split(/[\s/&,.]+|-(?!yu\b)/i).filter(Boolean);
  if (!mots.length) return false;
  const essai: Etiquettes = {};
  for (const mot of mots) {
    const pays = lirePays(mot);
    if (pays) essai.pays ??= pays;
    else if (!ranger(mot, essai, true) && !(PLATEFORMES.has(mot) && mots.length > 1)) return false;
  }
  vers.qualite ??= essai.qualite;
  vers.langue ??= essai.langue;
  vers.pays ??= essai.pays;
  if (essai.hdr) vers.hdr = true;
  if (essai.hevc) vers.hevc = true;
  return true;
}

const ENCADRE_DEBUT = /^(?:\[([^\]]{1,24})\]|\(([^)]{1,24})\)|\{([^}]{1,24})\}|\|\s*([^|]{1,24}?)\s*\|)[\s|:–—-]*/;
const SUIVI_DEBUT = /^\|?\s*([\p{L}\p{N}+&/ .-]{1,24}?)\s*(?:\||:|»|>|\s[–—-]\s)[\s|:–—-]*/u;
/** « IT: Chapter Two » est un film, pas une chaîne italienne. */
const FAUX_PREFIXE = /^\s*IT\s*[:–—-]+\s*(?:chap|welcome|bienvenue)/i;

function retirerPrefixes(s: string, vers: Etiquettes): string {
  for (let tour = 0; tour < 4; tour++) {
    if (FAUX_PREFIXE.test(s)) return s;
    const m = ENCADRE_DEBUT.exec(s) ?? SUIVI_DEBUT.exec(s);
    if (!m) return s;
    const groupe = m[1] ?? m[2] ?? m[3] ?? m[4] ?? '';
    const reste = s.slice(m[0].length);
    if (!reste || (vers.pays && lirePays(groupe.trim())) || !rangerGroupe(groupe, vers)) return s;
    s = reste;
  }
  return s;
}

const ANNEE_MAX = new Date().getFullYear() + 1;
function lireAnnee(mot: string): number | undefined {
  if (!/^(?:19|20)\d\d$/.test(mot)) return undefined;
  const a = Number(mot);
  return a >= 1900 && a <= ANNEE_MAX ? a : undefined;
}

const rogner = (s: string) => s.replace(/[\s|,;_–—-]+$/, '').replace(/\s:$/, '').replace(/^[\s|,;_–—-]+/, '');

function retirerSuffixes(s: string, vers: Etiquettes, avecAnnee: boolean): { reste: string; annee?: number } {
  let annee: number | undefined;
  let etiquetteVue = false;
  s = rogner(s) || s;
  for (;;) {
    const separe = /\s[|–—-]\s*[^\s|–—-]+$|\|\s*[^\s|]+$/.test(s);
    const m = /\s*[[({]([^[\](){}]*)[\])}]$/.exec(s);
    if (m) {
      const contenu = (m[1] ?? '').trim();
      const reste = rogner(s.slice(0, m.index));
      const an = avecAnnee ? lireAnnee(contenu) : undefined;
      if (!reste) break;
      if (an) annee ??= an;
      else if (contenu && !(!avecAnnee && /^\d$/.test(contenu)) && !rangerGroupe(contenu, vers)) break;
      etiquetteVue = true;
      s = reste;
      continue;
    }
    const f = /^(.*[\s|])([^\s|]+)$/.exec(s);
    if (!f) break;
    const reste = rogner(f[1] ?? '');
    const mot = f[2] ?? '';
    if (!plat(reste)) break;
    const an = avecAnnee && !annee ? lireAnnee(mot) : undefined;
    if (an) {
      if (!(separe || etiquetteVue) || /wonder woman$/i.test(reste)) break;
      annee = an;
    } else if (mot === 'FR' || mot === 'FRENCH') {
      vers.pays ??= 'FR';
      if (mot === 'FRENCH') vers.langue ??= 'VF';
    } else if (!ranger(mot, vers, separe || etiquetteVue, separe) && !(separe && rangerGroupe(mot, vers))) {
      break;
    }
    etiquetteVue = true;
    s = reste;
  }
  return { reste: s, annee };
}

// ─── Casse ───────────────────────────────────────────────────────────────────

const PETITS_MOTS = new Set('de du des le la les et à au aux en un une sur sous dans par pour avec sans ou ne pas que qui of the and in on at to for a an from with or'.split(' '));
const ROMAIN = /^(?=[IVX])X{0,3}(?:IX|IV|V?I{0,3})$/;
const majuscule = (m: string) => m.charAt(0).toUpperCase() + m.slice(1);

/** « LE COMTE DE MONTE-CRISTO » → « Le Comte de Monte-Cristo ». Un titre déjà en minuscules n’est pas touché. */
function enTitre(s: string): string {
  const lettres = s.replace(/[^\p{L}]/gu, '');
  if (lettres.length < 4 || s !== s.toUpperCase()) return s;
  let debut = true;
  return s.replace(/[\p{L}\p{N}]+|[^\p{L}\p{N}]+/gu, (m, position: number) => {
    if (!/[\p{L}\p{N}]/u.test(m)) {
      if (/[:(«"]|\s[–—-]\s/.test(m)) debut = true;
      return m;
    }
    const premier = debut;
    debut = false;
    if (/\d/.test(m) || (ROMAIN.test(m) && position > 0)) return m;
    const bas = m.toLowerCase();
    const elision = m.length <= 2 && /['’]/.test(s.charAt(position + m.length));
    if (!premier && (PETITS_MOTS.has(bas) || (elision && m.length === 1))) return bas;
    // « L’ODYSSÉE » → « l’Odyssée » ; « DON’T » → « Don’t »
    if (/['’]/.test(s.charAt(position - 1)) && m.length <= 2) return bas;
    return majuscule(bas);
  });
}

// ─── Titres, chaînes, catégories ─────────────────────────────────────────────

export function lireTitre(brut: string): TitreLu {
  const e: Etiquettes = {};
  const propre = preparer(brut);
  let s = retirerPrefixes(propre, e);
  const fin = retirerSuffixes(s, e, true);
  s = fin.reste;
  let annee = fin.annee;
  // Année entre parenthèses au milieu : « Blade Runner (1982) (Final Cut) »
  if (!annee) {
    const m = /\s*[([]((?:19|20)\d\d)[)\]]/.exec(s);
    const an = m && lireAnnee(m[1] ?? '');
    if (m && an && plat(s.replace(m[0], ''))) {
      annee = an;
      s = s.replace(m[0], ' ').replace(/\s+/g, ' ');
    }
  }
  const titre = enTitre(rogner(s).replace(/\s*\|\s*/g, ' - ')) || brut.trim();
  return { titre, annee, ...e, cle: plat(titre) || titre.toLowerCase() };
}

const SYMBOLES = '[#=*~_+•●★☆✪✦◉►▶◄<>|.:\\u2500-\\u25ff\\u2b00-\\u2bff–—-]';
const DECOR = new RegExp(`^\\s*(?:${SYMBOLES}\\s*){2,}[^]*(?:${SYMBOLES}\\s*){2,}$|^\\s*(?:${SYMBOLES}\\s*){3,}`);

export const cleChaine = (nom: string, pays?: string): string => `${pays ?? ''}:${plat(nom).replace(/ /g, '').replace(/sports/g, 'sport') || nom.toLowerCase()}`;

export function lireNomChaine(brut: string): ChaineLue {
  const separateur = DECOR.test(brut) || !plat(brut);
  const e: Etiquettes = {};
  const s = retirerSuffixes(retirerPrefixes(preparer(brut), e), e, false).reste;
  const nom = rogner(s).replace(/\s*\|\s*/g, ' ') || brut.trim();
  return { nom, ...e, cle: cleChaine(nom, e.pays), separateur };
}

const SIGLES = new Set('TNT VIP DC UFC NBA NFL NHL MLB MMA WWE HBO OCS RMC BFM PPV DAZN TV DOM TOM USA UK BBC ITV RTL MBC OSN AMC CNN ESPN NRJ TMC VR XXX LGBT DVD UEFA FIFA'.split(' '));
/** Mots que les listes écrivent sans accent, et noms propres. */
const MOTS = new Map<string, string>(
  Object.entries({
    GENERALISTE: 'généralistes', GENERALISTES: 'généralistes', COMEDIE: 'comédie', COMEDIES: 'comédies', DECOUVERTE: 'découverte', DECOUVERTES: 'découvertes',
    EPOUVANTE: 'épouvante', TELE: 'télé', REALITE: 'réalité', CINEMA: 'cinéma', ANIMES: 'animés', NOEL: 'Noël', NOUVEAUTE: 'nouveautés', NOUVEAUTES: 'nouveautés',
    RECENT: 'récents', RECENTS: 'récents', REGIONS: 'régions', REGIONALES: 'régionales', REGIONAL: 'régional', EVENEMENT: 'événements', EVENEMENTS: 'événements',
    ACTUALITE: 'actualités', ACTUALITES: 'actualités', FEERIQUE: 'féerique', AVENTURES: 'aventure', NETFLIX: 'Netflix', DISNEY: 'Disney', AMAZON: 'Amazon',
    PRIME: 'Prime', APPLE: 'Apple', PARAMOUNT: 'Paramount', HULU: 'Hulu', MARVEL: 'Marvel', CANAL: 'Canal', MAX: 'Max', CRUNCHYROLL: 'Crunchyroll',
    EUROSPORT: 'Eurosport', RAMADAN: 'Ramadan', STAR: 'Star', WARS: 'Wars', BOLLYWOOD: 'Bollywood', ANIMATIONS: 'animation',
  }),
);
const TYPES = new Set(['FILM', 'FILMS', 'MOVIE', 'MOVIES', 'VOD', 'SERIE', 'SERIES', 'SÉRIE', 'SÉRIES', 'CHAINE', 'CHAINES', 'CHAÎNE', 'CHAÎNES', 'CHANNEL', 'CHANNELS']);
const ADULTE = /(?:^|[^\p{L}])(?:xxx|adulte?s?|porno?|erotique|érotique|erotic|x-rated)(?![\p{L}])|18\s?\+|\+\s?18/iu;

export function lireNomCategorie(brut: string): CategorieLue {
  const e: Etiquettes = {};
  const propre = preparer(brut);
  const adulte = ADULTE.test(brut) && !/(?:jeunes?|young)\s+adult/i.test(brut);
  const gardes: string[] = [];
  let type = '';
  const segments = propre.split(/\s*[|:[\](){}»>]+\s*|\s+[–—-]+\s+/).filter(Boolean);
  segments.forEach((segment, i) => {
    const pays = lirePays(segment);
    if (pays && segments.length > 1) {
      e.pays ??= pays;
      return;
    }
    const mots = segment.split(' ').filter(Boolean);
    const reste = mots.filter((mot, j) => {
      const haut = mot.toUpperCase();
      if (TYPES.has(haut)) {
        type ||= haut;
        return false;
      }
      if (/^\p{Lu}{2,3}$/u.test(mot) && (j === 0 || j === mots.length - 1) && mots.length > 1 && lirePays(mot)) {
        e.pays ??= lirePays(mot);
        return false;
      }
      return !(ETIQUETTES.has(haut) && !ETIQUETTES.get(haut)?.faible && ranger(mot, e, false));
    });
    if (reste.length && !(i > 0 && !plat(reste.join(' ')))) gardes.push(reste.join(' '));
  });
  let nom = gardes.join(' - ');
  if (!plat(nom)) {
    const seul = segments.length === 1 ? undefined : e.pays;
    nom = e.langue === 'VOST' ? 'VOST' : e.qualite === '4K' ? 'En 4K' : type ? (/^S/.test(type) ? 'Séries' : /^CH/.test(type) ? 'Chaînes' : 'Films') : seul ? nomPays(seul) : brut.trim();
  } else {
    nom = nom
      .split(/( +)/)
      .map((mot) => {
        const haut = mot.toUpperCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
        if (haut === 'BEIN') return 'beIN';
        const connu = MOTS.get(haut);
        if (connu && (mot === mot.toUpperCase() || connu !== connu.toLowerCase())) return connu;
        return mot !== mot.toUpperCase() || SIGLES.has(haut) || /\d/.test(mot) ? mot : mot.toLowerCase();
      })
      .join('')
      .replace(/\bsci(?:ence)?[ -]?fi(?:ction)?\b/gi, 'science-fiction')
      .replace(/^beIN sports?/i, 'beIN Sports')
      .replace(/ - \p{L}/gu, (m) => m.toUpperCase());
    if (!nom.startsWith('beIN')) nom = majuscule(nom);
  }
  const cle = plat(nom)
    .split(' ')
    .map((m) => (m.length > 3 ? m.replace(/s$/, '') : m))
    .join(' ');
  return { nom, ...e, cle: `${e.pays ?? ''}:${cle}`, adulte };
}
