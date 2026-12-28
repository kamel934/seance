/** Lecture d’une liste M3U, morceau par morceau : certaines dépassent cent mégaoctets. */
import { brutVide, type Brut, type Genre, type SerieBrute } from './catalogue';

const VIDEO = /\.(mp4|mkv|avi|m4v|mov|wmv|flv|mpe?g|webm|3gp|divx|vob)$/;
const EPISODE = [
  /^(.*?)[\s._|:–—-]*\bS(\d{1,2})[\s._:-]*E(?:P(?:ISODE)?)?[\s._-]*(\d{1,4})\b[\s._:|–—-]*(.*)$/i,
  /^(.*?)[\s._|:–—-]*\bSaison\s*(\d{1,2})\b\D{0,6}[ÉE]p(?:isode)?s?[\s.]*(\d{1,4})\b[\s._:|–—-]*(.*)$/iu,
  /^(.*?)[\s._|:–—-]+(\d{1,2})x(\d{2,3})\b[\s._:|–—-]*(.*)$/i,
];

function lireEpisode(nom: string): { serie: string; saison: number; numero: number; titre?: string } | undefined {
  for (const forme of EPISODE) {
    const m = forme.exec(nom);
    if (m?.[1]?.trim()) return { serie: m[1].trim(), saison: Number(m[2]), numero: Number(m[3]), titre: m[4]?.trim() || undefined };
  }
  return undefined;
}

/** Certaines listes contiennent des « % » isolés : on garde alors le texte tel quel. */
function decoder(texte: string): string {
  try {
    return decodeURIComponent(texte);
  } catch {
    return texte;
  }
}

type Attributs = Record<string, string>;

function lireAttributs(ligne: string): { attributs: Attributs; nom: string } {
  const attributs: Attributs = {};
  const forme = /([\w-]+)=(?:"([^"]*)"|([^\s",]+))/g;
  let fin = 0;
  for (let m = forme.exec(ligne); m; m = forme.exec(ligne)) {
    attributs[(m[1] ?? '').toLowerCase()] = (m[2] ?? m[3] ?? '').trim();
    if (m[2] !== undefined) fin = forme.lastIndex;
  }
  const virgule = ligne.indexOf(',', fin);
  return { attributs, nom: virgule < 0 ? '' : ligne.slice(virgule + 1).trim() };
}

/** Adresse suivie d’en-têtes, à la mode de Kodi : http://…|User-Agent=…&Referer=… */
function separerEntetes(ligne: string, entetes: Record<string, string> | undefined) {
  const barre = ligne.indexOf('|');
  if (barre < 0) return { adresse: ligne, entetes };
  const tous = { ...entetes };
  for (const paire of ligne.slice(barre + 1).split('&')) {
    const [cle, valeur] = paire.split('=');
    if (cle && valeur) tous[cle] = decoder(valeur);
  }
  return { adresse: ligne.slice(0, barre), entetes: tous };
}

export class LecteurM3U {
  private readonly brut: Brut = brutVide();
  private readonly categories = new Set<string>();
  private readonly series = new Map<string, SerieBrute>();
  private reste = '';
  private courant?: { attributs: Attributs; nom: string };
  private groupe?: string;
  private entetes?: Record<string, string>;
  private entree = 0;

  /** Nombre d’entrées déjà lues, pour l’affichage de l’avancement. */
  get lues() {
    return this.entree;
  }

  pousser(morceau: string): void {
    const lignes = (this.reste + morceau).split(/\r\n|\n|\r(?!$)/);
    this.reste = lignes.pop() ?? '';
    for (const l of lignes) this.ligne(l);
  }

  terminer(): Brut {
    this.ligne(this.reste);
    this.reste = '';
    this.brut.series = [...this.series.values()];
    return this.brut;
  }

  private ligne(brute: string) {
    const l = brute.replace(/^\ufeff/, '').trim();
    if (!l) return;
    if (l.startsWith('#')) return this.directive(l);
    if (!/^[a-z][a-z0-9+.-]*:\/\//i.test(l)) return;
    const { adresse, entetes } = separerEntetes(l, this.entetes);
    const nom = this.courant?.nom || this.courant?.attributs['tvg-name'] || decoder(adresse.split('?')[0]?.split('/').pop() || adresse);
    this.ranger(adresse, nom, this.courant?.attributs ?? {}, entetes);
    this.courant = undefined;
    this.groupe = undefined;
    this.entetes = undefined;
  }

  private directive(l: string) {
    const haut = l.slice(0, 11).toUpperCase();
    if (haut.startsWith('#EXTINF')) this.courant = lireAttributs(l.slice(l.indexOf(':') + 1));
    else if (haut.startsWith('#EXTGRP')) this.groupe = l.slice(l.indexOf(':') + 1).trim();
    else if (haut.startsWith('#EXTVLCOPT')) {
      const m = /http-(user-agent|referrer|origin)=(.*)$/i.exec(l);
      if (m?.[1]) this.entetes = { ...this.entetes, [{ 'user-agent': 'User-Agent', referrer: 'Referer', origin: 'Origin' }[m[1].toLowerCase()] ?? m[1]]: (m[2] ?? '').trim() };
    } else if (haut.startsWith('#EXTM3U')) {
      const { attributs } = lireAttributs(l);
      for (const cle of ['url-tvg', 'x-tvg-url', 'tvg-url'])
        for (const g of (attributs[cle] ?? '').split(',')) if (/^https?:/i.test(g.trim()) && !this.brut.guides.includes(g.trim())) this.brut.guides.push(g.trim());
    }
  }

  private ranger(adresse: string, nom: string, a: Attributs, entetes?: Record<string, string>) {
    this.entree++;
    const chemin = (adresse.split('?')[0] ?? '').toLowerCase();
    const ext = /\.([a-z0-9]{2,5})$/.exec(chemin)?.[1];
    const type = (a['tvg-type'] ?? a['type'] ?? '').toLowerCase();
    const enSerie = lireEpisode(nom);
    const estEpisode = chemin.includes('/series/') || /^(serie|tvshow)/.test(type) || (enSerie && (VIDEO.test(chemin) || /\/movies?\//.test(chemin)));
    const estFilm = !estEpisode && (/\/(movies?|vod)\//.test(chemin) || VIDEO.test(chemin) || /^(movie|film|vod)/.test(type));
    const genre: Genre = estEpisode ? 'series' : estFilm ? 'films' : 'direct';
    const groupes = (a['group-title'] || this.groupe || '').split(';').map((g) => g.trim()).filter(Boolean);
    for (const g of groupes) {
      const cle = `${genre}:${g}`;
      if (this.categories.has(cle)) continue;
      this.categories.add(cle);
      this.brut.categories.push({ genre, cle: g, nom: g });
    }
    const image = a['tvg-logo'] || a['logo'] || undefined;
    // Sans date d’ajout, le numéro du flux en tient lieu : les plus grands sont les plus récents.
    const ajout = Number(/\/(\d{1,12})\.\w+$/.exec(chemin)?.[1] ?? this.entree);
    const acces = { adresse, ext, ...(entetes && Object.keys(entetes).length ? { entetes } : {}) };
    if (genre === 'direct') {
      const rejeu = Number(a['catchup-days'] || a['tvg-rec'] || a['timeshift'] || 0);
      const numero = Number(a['tvg-chno'] || a['channel-number'] || 0);
      this.brut.chaines.push({ nom, numero: numero || undefined, logo: image, epg: a['tvg-id'] || undefined, rejeu: rejeu > 0 ? rejeu : undefined, categories: groupes, acces });
    } else if (genre === 'films') {
      this.brut.films.push({ nom, affiche: image, categories: groupes, acces, ajout });
    } else {
      const { serie, saison, numero, titre } = enSerie ?? { serie: nom, saison: 1, numero: 0, titre: undefined };
      let s = this.series.get(serie);
      if (!s) {
        s = { nom: serie, affiche: image, categories: [], acces: {}, episodes: [], ajout: 0 };
        this.series.set(serie, s);
      }
      s.ajout = Math.max(s.ajout ?? 0, ajout);
      for (const g of groupes) if (!s.categories.includes(g)) s.categories.push(g);
      s.episodes?.push({ saison, numero: numero || (s.episodes.length + 1), titre, image, acces });
    }
  }
}

export function lireM3U(texte: string): Brut {
  const lecteur = new LecteurM3U();
  lecteur.pousser(texte);
  return lecteur.terminer();
}
