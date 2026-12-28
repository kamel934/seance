/** Une source : là où l’appli va chercher chaînes, films et séries. */
import { plat } from './titres';

export interface AccesXtream {
  genre: 'xtream';
  /** Adresse sans barre finale : http://exemple.tv:8080 */
  serveur: string;
  utilisateur: string;
  motDePasse: string;
}
export interface AccesLien {
  genre: 'm3u';
  lien: string;
  guide?: string;
}
export interface AccesFichier {
  genre: 'fichier';
  /** Emplacement de la copie gardée dans l’appli. */
  chemin: string;
  nomFichier: string;
  guide?: string;
}
export type Acces = AccesXtream | AccesLien | AccesFichier;

export interface Source {
  id: string;
  nom: string;
  acces: Acces;
  /** Fin de l’abonnement, quand le fournisseur la donne. */
  fin?: number;
  connexions?: number;
  /** Le fournisseur sait envoyer le direct en HLS (.m3u8), le format de l’iPhone. */
  hls?: boolean;
}

/** « exemple.tv:8080/c/ » → « http://exemple.tv:8080 » */
export function nettoyerServeur(saisie: string): string | undefined {
  let s = saisie.trim().replace(/[\s"'<>«»]+/g, '');
  if (!s) return undefined;
  if (!/^https?:\/\//i.test(s)) s = `http://${s.replace(/^[a-z]+:\/\//i, '')}`;
  const m = /^(https?):\/\/([^/?#]+)([^?#]*)/i.exec(s);
  if (!m?.[1] || !m[2] || !/^[^\s@]+$/.test(m[2])) return undefined;
  const chemin = (m[3] ?? '').replace(/\/(?:c|get\.php|player_api\.php|panel_api\.php|xmltv\.php|index\.php|live|movie|series)?\/*$/i, '').replace(/\/+$/, '');
  return `${m[1].toLowerCase()}://${m[2].toLowerCase()}${chemin}`;
}

/** Un lien M3U de fournisseur Xtream contient les identifiants : l’accès Xtream est plus rapide et plus complet. */
export function xtreamDepuisLien(lien: string): AccesXtream | undefined {
  const [adresse, question] = lien.trim().split('?');
  if (!adresse || !question || !/\/(?:get|player_api|panel_api|xmltv)\.php$/i.test(adresse)) return undefined;
  const lire = (nom: string) => {
    const v = new RegExp(`(?:^|&)${nom}=([^&\\s]*)`, 'i').exec(question)?.[1];
    if (!v) return undefined;
    try {
      return decodeURIComponent(v);
    } catch {
      return v;
    }
  };
  const serveur = nettoyerServeur(adresse);
  const utilisateur = lire('username');
  const motDePasse = lire('password');
  return serveur && utilisateur && motDePasse ? { genre: 'xtream', serveur, utilisateur, motDePasse } : undefined;
}

const ETIQUETTE = {
  utilisateur: /^(?:nom d utilisateur|nom utilisateur|utilisateur|identifiant|login|user ?name|user|usuario|compte|id)$/,
  motDePasse: /^(?:mot de passe|mdp|password|pass ?word|pass|pwd|code|contrasena)$/,
  serveur: /^(?:(?:serveur|server|host|hote|portail|portal|dns|adresse|url)(?: (?:du serveur|serveur|server|url|xtream|http|host|dns|principal))*)$/,
  port: /^port$/,
};

/**
 * Lit le message envoyé par un fournisseur, quelles que soient sa langue et sa mise en forme,
 * et en tire de quoi remplir les champs.
 */
export function lireMessage(message: string): AccesXtream | AccesLien | undefined {
  // Certains messages collent deux blocs : « …output=mpegtsXtream Codes: »
  const texte = message.replace(/(output=(?:mpegts|ts|m3u8|hls|rtmp))(?=[A-Z])/g, '$1\n').replace(/[\u200b-\u200f\ufeff]/g, '');
  const liens = texte.match(/https?:\/\/[^\s"'<>«»]+/gi) ?? [];

  const champs: Partial<Record<keyof typeof ETIQUETTE, string>> = {};
  let attendu: keyof typeof ETIQUETTE | undefined;
  for (const ligne of texte.split(/[\r\n]+|\s[|;]\s/)) {
    if (!ligne.trim()) continue;
    const m = /^([^:=]{1,60}?)\s*[:=]+\s*(.*)$/.exec(ligne.trim().replace(/^(https?):/i, '$1\u0000'));
    const nomBrut = m ? m[1] : ligne;
    const nom = plat((nomBrut ?? '').replace(/\([^)]*\)|\*+/g, ' ')).replace(/^(?:votre|your|xtream(?: codes?)?|iptv) /, '');
    const valeur = (m?.[2] ?? '').replace(/\u0000/g, ':').replace(/[*`]+/g, '').trim();
    const champ = (Object.keys(ETIQUETTE) as (keyof typeof ETIQUETTE)[]).find((c) => ETIQUETTE[c].test(nom));
    if (champ) {
      if (valeur) champs[champ] ??= valeur.split(/\s+/)[0];
      attendu = valeur ? undefined : champ;
    } else if (attendu && !m) {
      champs[attendu] ??= ligne.trim().split(/\s+/)[0];
      attendu = undefined;
    }
  }

  let serveur = champs.serveur && nettoyerServeur(champs.serveur);
  if (serveur && champs.port && !/:\d+$/.test(serveur)) serveur += `:${champs.port.replace(/\D/g, '')}`;
  if (serveur && champs.utilisateur && champs.motDePasse) return { genre: 'xtream', serveur, utilisateur: champs.utilisateur, motDePasse: champs.motDePasse };

  for (const l of liens) {
    const x = xtreamDepuisLien(l);
    if (x) return x;
  }
  const m3u = liens.find((l) => /\.m3u8?(?:$|\?)|type=m3u|\/playlist|get\.php/i.test(l));
  if (m3u) {
    const guide = liens.find((l) => l !== m3u && /xmltv|epg|\.xml(?:\.gz)?(?:$|\?)/i.test(l));
    return { genre: 'm3u', lien: m3u, ...(guide ? { guide } : {}) };
  }
  if (champs.utilisateur && champs.motDePasse && liens[0]) {
    const s = nettoyerServeur(liens[0]);
    if (s) return { genre: 'xtream', serveur: s, utilisateur: champs.utilisateur, motDePasse: champs.motDePasse };
  }
  return undefined;
}
