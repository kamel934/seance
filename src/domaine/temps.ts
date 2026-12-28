/** Heures, durées et nombres à la française. Espaces insécables : une heure ne se coupe jamais en fin de ligne. */
const ESPACE = '\u00a0';
const FINE = '\u202f';
const deux = (n: number) => String(n).padStart(2, '0');

const JOURS = ['Dimanche', 'Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi'];
const MOIS = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];

/** « 20 h 47 », « 21 h » */
export function heure(ms: number): string {
  const d = new Date(ms);
  return d.getHours() + ESPACE + 'h' + (d.getMinutes() ? ESPACE + deux(d.getMinutes()) : '');
}

/** « 2 h 14 », « 52 min », à partir de secondes. */
export function duree(secondes: number): string {
  const m = Math.max(1, Math.round(secondes / 60));
  if (m < 60) return `${m}${ESPACE}min`;
  return `${Math.floor(m / 60)}${ESPACE}h${m % 60 ? ESPACE + deux(m % 60) : ''}`;
}

export const reste = (position: number, total: number): string => `reste ${duree(total - position)}`;

/** « 8 248 » */
export const nombre = (n: number): string => String(n).replace(/\B(?=(\d{3})+(?!\d))/g, FINE);

/** « 1,4 Go », « 320 Mo » */
export function octets(n: number): string {
  if (n < 1e9) return `${Math.round(n / 1e6)}${ESPACE}Mo`;
  return `${(n / 1e9).toFixed(n < 1e10 ? 1 : 0).replace('.', ',')}${ESPACE}Go`;
}

/** « 1:01:15 » */
export function minutage(secondes: number): string {
  const s = Math.floor(Math.abs(secondes));
  const h = Math.floor(s / 3600);
  const m = Math.floor(s / 60) % 60;
  return `${secondes < 0 ? '-' : ''}${h ? `${h}:${deux(m)}` : m}:${deux(s % 60)}`;
}

/** « 14 mars 2027 » */
export function date(ms: number): string {
  const d = new Date(ms);
  return `${d.getDate() === 1 ? '1er' : d.getDate()} ${MOIS[d.getMonth()]} ${d.getFullYear()}`;
}

/** « Aujourd’hui », « Demain », « Vendredi 1er janvier » */
export function jour(ms: number, maintenant = Date.now()): string {
  const minuit = (t: number) => new Date(t).setHours(0, 0, 0, 0);
  const ecart = Math.round((minuit(ms) - minuit(maintenant)) / 86_400_000);
  if (ecart === 0) return 'Aujourd’hui';
  if (ecart === 1) return 'Demain';
  if (ecart === -1) return 'Hier';
  const d = new Date(ms);
  return `${JOURS[d.getDay()]} ${d.getDate() === 1 ? '1er' : d.getDate()} ${MOIS[d.getMonth()]}`;
}

/** « En ce moment, jusqu’à 22 h 50 », « Ce soir à 21 h 10 », « Demain à 20 h 50 » */
export function quand(debut: number, fin: number, maintenant = Date.now()): string {
  if (debut <= maintenant && fin > maintenant) return `En ce moment, jusqu’à ${heure(fin)}`;
  const h = new Date(debut).getHours();
  const nomJour = jour(debut, maintenant);
  if (h < 5 && debut > maintenant && debut - maintenant < 12 * 3600_000) return `Cette nuit à ${heure(debut)}`;
  return `${nomJour === 'Aujourd’hui' && h >= 18 ? 'Ce soir' : nomJour} à ${heure(debut)}`;
}
