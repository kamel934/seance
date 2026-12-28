/** Aperçu dans un navigateur : les vidéos restent en mémoire jusqu’à la fermeture de la page. */
import type { Magasin } from '@/domaine/telechargements';

const gardes = new Map<string, { adresse: string; taille: number }>();
const arrets = new Map<string, AbortController>();

export const magasin: Magasin = {
  async lancer(fichier, { adresse, entetes }, avancer) {
    const arret = new AbortController();
    arrets.set(fichier, arret);
    try {
      const reponse = await fetch(adresse, { headers: entetes, signal: arret.signal });
      const total = Number(reponse.headers.get('content-length')) || 0;
      const lecteur = reponse.body?.getReader();
      const morceaux: Uint8Array<ArrayBuffer>[] = [];
      let recu = 0;
      if (!reponse.ok || !lecteur) throw new Error(`Réponse ${reponse.status}`);
      for (;;) {
        const { done, value } = await lecteur.read();
        if (done) break;
        morceaux.push(value);
        recu += value.length;
        avancer(recu, total);
      }
      gardes.set(fichier, { adresse: URL.createObjectURL(new Blob(morceaux, { type: 'video/mp4' })), taille: recu });
      return 'fini';
    } catch (e) {
      if (arret.signal.aborted) return 'pause';
      throw e;
    }
  },
  pause: (fichier) => arrets.get(fichier)?.abort(),
  effacer(fichier) {
    arrets.get(fichier)?.abort();
    const g = gardes.get(fichier);
    if (g) URL.revokeObjectURL(g.adresse);
    gardes.delete(fichier);
  },
  taille: (fichier) => gardes.get(fichier)?.taille ?? 0,
  libre: () => Infinity,
};

export const adresseLocale = (fichier: string): string => gardes.get(fichier)?.adresse ?? '';
