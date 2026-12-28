/** Lecture d’un guide TV XMLTV au fil du téléchargement : seuls les programmes utiles sont gardés. */
import { plat } from './titres';
import type { Programme } from './xtream';

interface ChaineDuGuide {
  id: string;
  epg?: string;
  nom: string;
}
export interface Fenetre {
  de: number;
  a: number;
}

const NOMMEES: Record<string, string> = { amp: '&', lt: '<', gt: '>', quot: '"', apos: '’', nbsp: ' ', eacute: 'é', egrave: 'è', agrave: 'à', ccedil: 'ç' };

function decoder(s: string): string {
  return s
    .split(/(<!\[CDATA\[[^]*?\]\]>)/)
    .map((bout) =>
      bout.startsWith('<![CDATA[')
        ? bout.slice(9, -3)
        : bout.replace(/<[^>]*>/g, ' ').replace(/&(?:#x([0-9a-f]+)|#(\d+)|(\w+));/gi, (tout, hexa?: string, decimal?: string, nom?: string) => {
            if (nom) return NOMMEES[nom.toLowerCase()] ?? tout;
            const code = hexa ? parseInt(hexa, 16) : Number(decimal);
            return code > 0 && code <= 0x10ffff ? String.fromCodePoint(code) : '';
          }),
    )
    .join('')
    .replace(/\s+/g, ' ')
    .trim();
}

/** « 20261228204500 +0100 » ; sans fuseau, c’est l’heure universelle. */
function instant(s: string | undefined): number | undefined {
  const m = /^(\d{4})(\d\d)(\d\d)(\d\d)?(\d\d)?(\d\d)?\s*(?:([+-])(\d\d):?(\d\d))?/.exec(s?.trim() ?? '');
  if (!m) return undefined;
  const t = Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4] ?? 0), Number(m[5] ?? 0), Number(m[6] ?? 0));
  const decalage = m[7] ? (Number(m[8]) * 60 + Number(m[9])) * 60_000 * (m[7] === '-' ? -1 : 1) : 0;
  return t - decalage;
}

const attribut = (balise: string, nom: string) => {
  const m = new RegExp(`\\s${nom}\\s*=\\s*(?:"([^"]*)"|'([^']*)')`, 'i').exec(balise);
  return m ? (m[1] ?? m[2]) : undefined;
};
const enfant = (bloc: string, nom: string) => {
  const m = new RegExp(`<${nom}(?:\\s[^>]*)?>([^]*?)</${nom}>`, 'i').exec(bloc);
  return m ? decoder(m[1] ?? '') || undefined : undefined;
};
/** Deux écritures du même identifiant de chaîne se valent : « A&E.us » et « A&amp;E.us ». */
const memeId = (s: string | undefined) => decoder(s ?? '').toLowerCase();
const compact = (nom: string) => plat(nom).replace(/ /g, '');

export class LecteurXMLTV {
  private readonly parEpg = new Map<string, string[]>();
  private readonly parNom = new Map<string, string[]>();
  /** Identifiant du guide → chaînes de l’appli. */
  private readonly liens = new Map<string, string[]>();
  private readonly resultat = new Map<string, Programme[]>();
  private tampon = '';

  constructor(
    chaines: ChaineDuGuide[],
    private readonly fenetre: Fenetre,
  ) {
    const ajouter = (dans: Map<string, string[]>, cle: string, id: string) => {
      const l = dans.get(cle);
      if (l) l.push(id);
      else dans.set(cle, [id]);
    };
    for (const c of chaines) {
      if (c.epg) ajouter(this.parEpg, memeId(c.epg), c.id);
      else ajouter(this.parNom, compact(c.nom), c.id);
    }
  }

  pousser(morceau: string): void {
    this.tampon += morceau;
    const forme = /<(programme|channel)\b[^]*?<\/\1\s*>/gi;
    let fin = 0;
    for (let m = forme.exec(this.tampon); m; m = forme.exec(this.tampon)) {
      if (m[1]?.toLowerCase() === 'channel') this.chaine(m[0]);
      else this.programme(m[0]);
      fin = forme.lastIndex;
    }
    this.tampon = this.tampon.slice(fin);
    // Rien d’ouvert : inutile de garder ce qui précède la dernière balise.
    const ouverte = this.tampon.search(/<(?:programme|channel)\b/i);
    if (ouverte > 0) this.tampon = this.tampon.slice(ouverte);
    else if (ouverte < 0) this.tampon = this.tampon.slice(-12);
  }

  terminer(): Record<string, Programme[]> {
    this.tampon = '';
    const guide: Record<string, Programme[]> = {};
    for (const [id, liste] of this.resultat) {
      liste.sort((a, b) => a.debut - b.debut);
      guide[id] = liste.filter((p, i) => p.debut !== liste[i - 1]?.debut);
    }
    return guide;
  }

  private chaine(bloc: string) {
    const id = memeId(attribut(bloc, 'id'));
    if (!id || this.parEpg.has(id)) return;
    for (const m of bloc.matchAll(/<display-name[^>]*>([^<]*)<\/display-name>/gi)) {
      const chaines = this.parNom.get(compact(decoder(m[1] ?? '')));
      if (chaines) return void this.liens.set(id, chaines);
    }
  }

  private programme(bloc: string) {
    const balise = bloc.slice(0, bloc.indexOf('>') + 1);
    const id = memeId(attribut(balise, 'channel'));
    const chaines = id && (this.parEpg.get(id) ?? this.liens.get(id));
    if (!chaines) return;
    const debut = instant(attribut(balise, 'start'));
    const fin = instant(attribut(balise, 'stop'));
    if (!debut || !fin || fin <= debut || fin < this.fenetre.de || debut > this.fenetre.a) return;
    const titre = enfant(bloc, 'title');
    if (!titre) return;
    const resume = enfant(bloc, 'desc');
    const p: Programme = { debut, fin, titre, ...(resume ? { resume } : {}) };
    for (const c of chaines) {
      const l = this.resultat.get(c);
      if (l) l.push(p);
      else this.resultat.set(c, [p]);
    }
  }
}
