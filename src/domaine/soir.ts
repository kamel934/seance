/** « Ce soir » : ce qui passe en soirée sur chaque chaîne, et les matchs du jour. */
import { plat } from './titres';
import type { Programme } from './xtream';

export interface Diffuse<C> {
  chaine: C;
  programme: Programme;
}

const MINUTE = 60_000;
const HEURE = 60 * MINUTE;

const aHeure = (t: number, h: number, m = 0) => new Date(t).setHours(h, m, 0, 0);
/** Avant quatre heures du matin, on est encore dans la soirée de la veille. */
const jourTele = (t: number) => (new Date(t).getHours() < 4 ? aHeure(t, 0) - 12 * HEURE : t);

/** Le grand programme de la soirée : le premier qui commence après 20 h 30 et dure assez longtemps. */
export function programmeDuSoir(programmes: readonly Programme[] | undefined, maintenant: number): Programme | undefined {
  const jour = jourTele(maintenant);
  const debut = aHeure(jour, 20, 30);
  const fin = aHeure(jour, 23, 45);
  const soiree = (programmes ?? []).filter((p) => p.debut >= debut && p.debut <= fin && p.fin > maintenant);
  // À 20 h 30 passent encore la météo et la publicité : la vraie soirée est plus longue.
  return soiree.find((p) => p.fin - p.debut >= 40 * MINUTE) ?? soiree.sort((a, b) => b.fin - b.debut - (a.fin - a.debut))[0];
}

export function ceSoir<C extends { id: string }>(chaines: readonly C[], guide: Record<string, Programme[] | undefined>, maintenant: number): Diffuse<C>[] {
  return chaines.flatMap((chaine) => {
    const programme = programmeDuSoir(guide[chaine.id], maintenant);
    return programme ? [{ chaine, programme }] : [];
  });
}

const SPORT = /\b(?:foot(?:ball)?|futsal|ligue [12]|ligue des (?:champions|nations)|ligue europa|champions league|europa league|premier league|liga|serie a|bundesliga|coupe d[eu]|can \d{4}|euro \d{4}|rugby|top 14|pro d2|six nations|basket(?:ball)?|nba|euroligue|handball|starligue|volley(?:ball)?|tennis|roland garros|wimbledon|atp|wta|formule 1|f1|motogp|grand prix|biathlon|ski|cyclisme|tour de france|boxe|mma|ufc|nfl|nhl|hockey|athletisme|natation|golf)\b/;
/** Autour du match, mais pas le match. */
const AUTOUR = /\b(?:resume|resumes|rediff(?:usion)?|replay|best of|magazine|le mag|debrief|avant match|apres match|zapping|retro|documentaire|journal|classique|meilleurs moments|highlights|studio)\b/;
/** « Marseille – Lyon », « PSG / OM », « Lens vs Lille » : deux équipes, sans chiffre isolé. */
const DUEL = /[\p{L}\d.)]\s+(?:[-–—/]|vs?\.?|contre)\s+[\p{L}\d(]/iu;

export const chaineDeSport = (c: { nom: string }, categories: readonly string[]): boolean => [c.nom, ...categories].some((n) => /\b(?:sports?|foot|bein|eurosport|equipe|rmc sport|dazn|ligue 1|nba|golf|automoto|stade)\b/.test(plat(n)));

export function estMatch(titre: string, surChaineDeSport: boolean): boolean {
  const t = plat(titre);
  if (AUTOUR.test(t)) return false;
  // Ailleurs, « Bonnie – Clyde » serait un film : il faut aussi un mot du sport.
  return DUEL.test(titre) ? surChaineDeSport || SPORT.test(t) : surChaineDeSport && SPORT.test(t);
}

/** Matchs du jour, en cours ou à venir, par heure ; le même match sur deux chaînes n’apparaît qu’une fois. */
export function matchsDuJour<C extends { id: string }>(chaines: readonly C[], guide: Record<string, Programme[] | undefined>, sport: (c: C) => boolean, maintenant: number): Diffuse<C>[] {
  const fin = aHeure(aHeure(jourTele(maintenant), 12) + 24 * HEURE, 4);
  const vus = new Set<string>();
  return chaines
    .flatMap((chaine) => {
      const deSport = sport(chaine);
      return (guide[chaine.id] ?? []).filter((p) => p.fin > maintenant && p.debut < fin && p.fin - p.debut >= 40 * MINUTE && estMatch(p.titre, deSport)).map((programme) => ({ chaine, programme }));
    })
    .sort((a, b) => a.programme.debut - b.programme.debut)
    .filter(({ programme: p }) => {
      const cle = `${plat(p.titre)}@${Math.round(p.debut / (15 * MINUTE))}`;
      return !vus.has(cle) && vus.add(cle);
    });
}
