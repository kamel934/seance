/**
 * Films et épisodes gardés sur l’iPhone : une file, un seul à la fois, car chaque téléchargement occupe un écran de l’abonnement.
 * Ne connaît ni les fichiers ni le réseau : il parle à un `Magasin`, branché ailleurs.
 */
import { signature, type Version } from './catalogue';
import type { Repere } from './reprise';
import type { Media } from './seance';

export interface Telechargement {
  /** « film:ID », « serie:ID:S:E » : la clé du média. */
  cle: string;
  repere: Repere;
  sousTitre?: string;
  affiche?: string;
  /** Version gardée, sans son adresse : elle contient souvent des codes. */
  version: Version;
  ext: string;
  /** Nom du fichier : son dossier change quand l’appli est mise à jour. */
  fichier: string;
  /** Octets. */
  recu: number;
  total: number;
  etat: 'attente' | 'cours' | 'pause' | 'fini' | 'echec';
  erreur?: string;
  date: number;
}

/** Une adresse à garder. */
export interface Candidat {
  adresse: string;
  ext: string;
  entetes?: Record<string, string>;
  version: Version;
}

/** Ce que répond le serveur pour cette adresse ; code 0 s’il se tait. */
export interface Reponse {
  code: number;
  type?: string;
  taille?: number;
}

export interface Magasin {
  /** Rend « pause » si on l’a interrompu ; échoue si le transfert est coupé. */
  lancer: (fichier: string, c: Candidat, avancer: (recu: number, total: number) => void) => Promise<'fini' | 'pause'>;
  pause: (fichier: string) => void;
  /** Arrête le transfert et efface tout ce qui en reste. */
  effacer: (fichier: string) => void;
  /** Octets gardés ; 0 si le fichier n’existe pas. */
  taille: (fichier: string) => number;
  /** Octets libres sur l’iPhone. */
  libre: () => number;
}

export interface Dehors {
  magasin: Magasin;
  /** Adresses possibles pour ce titre, la meilleure d’abord. */
  candidats: (cle: string, version: Version) => Promise<Candidat[]>;
  sonder: (c: Candidat) => Promise<Reponse>;
  lire: () => Telechargement[];
  ecrire: (l: Telechargement[]) => void;
}

/** De la place pour le système et le reste. */
const MARGE = 500e6;
const PAS = 800;

export const REFUS = {
  interdit: 'Ton fournisseur refuse ce téléchargement. Si une vidéo est en cours ailleurs, arrête-la, puis réessaie.',
  absent: 'Ce fichier n’est plus chez ton fournisseur.',
  muet: 'Le serveur ne répond pas. Vérifie ta connexion, puis réessaie.',
  format: 'Ce titre n’existe pas dans un format que l’iPhone peut garder.',
  place: 'Il n’y a plus assez de place sur l’iPhone.',
  coupe: 'Le téléchargement a été coupé.',
  efface: 'L’iPhone a effacé ce fichier pour faire de la place.',
} as const;

/** Le serveur donne-t-il vraiment la vidéo ? Beaucoup répondent « tout va bien » avec une page d’explication. */
export function direRefus({ code, type = '' }: Reponse): string | undefined {
  if (code === 0 || code >= 500) return REFUS.muet;
  if (code === 404 || code === 410) return REFUS.absent;
  if (code !== 200 && code !== 206) return REFUS.interdit;
  return /^(?:text|application\/(?:json|xml|xhtml))/i.test(type) ? REFUS.interdit : undefined;
}

const nettoyer = ({ adresse: _a, entetes: _e, flux: _f, ...v }: Version): Version => v;
const nomFichier = (cle: string, ext: string) => `${cle.normalize('NFD').replace(/[^\w-]+/g, '-').slice(0, 80)}-${[...cle].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7).toString(36)}.${ext}`;

export function creerTelechargements({ magasin, candidats, sonder, lire, ecrire }: Dehors) {
  let actif: string | undefined;
  const trouver = (cle: string) => lire().find((t) => t.cle === cle);
  const changer = (cle: string, e: Partial<Telechargement>) => ecrire(lire().map((t) => (t.cle === cle ? { ...t, ...e } : t)));

  async function traiter(t: Telechargement): Promise<void> {
    const { cle } = t;
    /** Mis en pause ou supprimé entre-temps. */
    const abandonne = () => trouver(cle)?.etat !== 'cours';
    const rater = (erreur: string) => void (!abandonne() && changer(cle, { etat: 'echec', erreur }));
    changer(cle, { etat: 'cours', erreur: undefined });
    let refus: string = REFUS.format;
    for (const c of await candidats(cle, t.version)) {
      const reponse = await sonder(c);
      if (abandonne()) return;
      const non = direRefus(reponse);
      if (non) {
        refus = non;
        // Un serveur muet le restera pour les autres versions.
        if (reponse.code === 0) break;
        continue;
      }
      if (reponse.taille && reponse.taille + MARGE > magasin.libre()) return rater(REFUS.place);
      const fichier = nomFichier(cle, c.ext);
      if (fichier !== t.fichier) magasin.effacer(t.fichier);
      changer(cle, { fichier, ext: c.ext, version: nettoyer(c.version), total: reponse.taille ?? t.total });
      let vu = 0;
      try {
        const fin = await magasin.lancer(fichier, c, (recu, total) => {
          if (Date.now() - vu < PAS || abandonne()) return;
          vu = Date.now();
          changer(cle, { recu, total: total > 0 ? total : (reponse.taille ?? 0) });
        });
        if (abandonne()) return;
        if (fin === 'pause') return changer(cle, { etat: 'pause' });
        const taille = magasin.taille(fichier);
        // Coupé avant la fin sans que personne ne le dise.
        if (!taille || (reponse.taille && taille < reponse.taille * 0.98)) return rater(REFUS.coupe);
        changer(cle, { etat: 'fini', recu: taille, total: taille });
      } catch {
        rater(REFUS.coupe);
      }
      return;
    }
    if (!abandonne()) rater(refus);
  }

  function suivre() {
    if (actif) return;
    const t = lire().find((x) => x.etat === 'attente');
    if (!t) return;
    actif = t.cle;
    void traiter(t)
      .catch(() => changer(t.cle, { etat: 'echec', erreur: REFUS.muet }))
      .finally(() => {
        actif = undefined;
        suivre();
      });
  }

  const gestion = {
    /** Après un redémarrage : ce qui était en route attend qu’on le relance. */
    ouvrir() {
      ecrire(
        lire().map((t) => {
          if (t.etat === 'cours' || t.etat === 'attente') return { ...t, etat: 'pause' as const };
          return t.etat === 'fini' && !magasin.taille(t.fichier) ? { ...t, etat: 'echec' as const, erreur: REFUS.efface, recu: 0 } : t;
        }),
      );
    },

    ajouter(m: Media, version: Version, affiche?: string) {
      if (!m.repere || trouver(m.cle)) return;
      const ext = version.ext ?? 'mp4';
      ecrire([...lire(), { cle: m.cle, repere: m.repere, sousTitre: m.sousTitre, affiche, version: nettoyer(version), ext, fichier: nomFichier(m.cle, ext), recu: 0, total: 0, etat: 'attente', date: Date.now() }]);
      suivre();
    },

    pause(cle: string) {
      const t = trouver(cle);
      if (t?.etat !== 'cours' && t?.etat !== 'attente') return;
      changer(cle, { etat: 'pause' });
      magasin.pause(t.fichier);
    },

    reprendre(cle: string) {
      const t = trouver(cle);
      if (t?.etat !== 'pause' && t?.etat !== 'echec') return;
      changer(cle, { etat: 'attente', erreur: undefined });
      suivre();
    },

    retirer(cle: string) {
      const t = trouver(cle);
      if (!t) return;
      ecrire(lire().filter((x) => x.cle !== cle));
      magasin.effacer(t.fichier);
    },
  };
  return gestion;
}

/** Le fichier gardé convient-il ? Pas si l’utilisateur a choisi une autre version depuis. */
export const convient = (t: Telechargement, choisie: Version | undefined): boolean => t.etat === 'fini' && (!choisie || signature(choisie) === signature(t.version));

/** De quoi lire un titre gardé quand le catalogue ne le connaît plus, ou sans connexion. */
export function mediaGarde(t: Telechargement, tous: readonly Telechargement[], depart: number): Media {
  const { repere: r } = t;
  const rang = (x: Repere) => (x.saison ?? 0) * 10_000 + (x.numero ?? 0);
  const apres = r.genre === 'episode' ? tous.filter((x) => x.etat === 'fini' && x.repere.genre === 'episode' && x.repere.id === r.id && rang(x.repere) > rang(r)).sort((a, b) => rang(a.repere) - rang(b.repere))[0] : undefined;
  return { cle: t.cle, genre: r.genre, titre: r.titre, sousTitre: t.sousTitre, image: r.image, versions: [t.version], depart, repere: r, suivant: apres?.repere };
}
