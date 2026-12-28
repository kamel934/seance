/** Beaucoup de fournisseurs renvoient vers les images de TMDB, qui existent en plusieurs tailles. */
const TMDB = /^(https?:\/\/[^/]*tmdb\.org\/t\/p\/)[^/]+(\/.+)$/i;

export type Taille = 'vignette' | 'affiche' | 'fond' | 'plein';
const LARGEURS: Record<Taille, string> = { vignette: 'w300', affiche: 'w500', fond: 'w1280', plein: 'original' };

/** La même image, à la taille utile : ni floue, ni trop lourde. */
export function aLaTaille(adresse: string, taille: Taille): string {
  const m = TMDB.exec(adresse);
  return m ? `${m[1]}${LARGEURS[taille]}${m[2]}` : adresse;
}

type Rvb = [number, number, number];

/** Assombrit une couleur moyenne pour en faire un fond de page où le blanc reste lisible. */
export function enFond([r, v, b]: Rvb): string {
  const max = Math.max(r, v, b);
  const min = Math.min(r, v, b);
  const clair = (max + min) / 510;
  const ecart = (max - min) / 255;
  const saturation = ecart === 0 ? 0 : ecart / (1 - Math.abs(2 * clair - 1));
  const teinte = ecart === 0 ? 0 : max === r ? ((v - b) / (max - min) + 6) % 6 : max === v ? (b - r) / (max - min) + 2 : (r - v) / (max - min) + 4;
  const s = Math.min(0.62, saturation * 1.3);
  const l = Math.min(0.2, Math.max(0.1, clair * 0.45));
  const c = (1 - Math.abs(2 * l - 1)) * s;
  const x = c * (1 - Math.abs((teinte % 2) - 1));
  const m = l - c / 2;
  const base: Rvb = teinte < 1 ? [c, x, 0] : teinte < 2 ? [x, c, 0] : teinte < 3 ? [0, c, x] : teinte < 4 ? [0, x, c] : teinte < 5 ? [x, 0, c] : [c, 0, x];
  return `#${base.map((n) => Math.round((n + m) * 255).toString(16).padStart(2, '0')).join('')}`;
}

const TEINTES = ['#3d2a52', '#1f3d4a', '#4a2f22', '#23412f', '#4a2438', '#2a3560', '#4a3d1c', '#234448', '#46272a', '#33333f'];

/** Couleur stable d’un titre sans affiche. */
export function teinte(cle: string): string {
  let h = 0;
  for (let i = 0; i < cle.length; i++) h = (h * 31 + cle.charCodeAt(i)) >>> 0;
  return TEINTES[h % TEINTES.length] ?? '#33333f';
}

/** Couleur moyenne contenue dans une empreinte blurhash. */
export function couleurBlurhash(empreinte: string): Rvb {
  const signes = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz#$%*+,-.:;=?@[]^_{|}~';
  let n = 0;
  for (const s of empreinte.slice(2, 6)) n = n * 83 + Math.max(0, signes.indexOf(s));
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
}
