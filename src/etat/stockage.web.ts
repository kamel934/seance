/** Aperçu dans un navigateur, pour les essais : rien n’y est chiffré. */
import { createJSONStorage } from 'zustand/middleware';

export const reglages = () => createJSONStorage(() => localStorage);

const rangement = {
  lire: async (cle: string) => localStorage.getItem(cle),
  ecrire: async (cle: string, valeur: string) => localStorage.setItem(cle, valeur),
  effacer: async (cle: string) => localStorage.removeItem(cle),
};
export const secrets = rangement;
export const listes = rangement;

export const fichiers = {
  lire: (nom: string) => Promise.resolve(localStorage.getItem(`fichier.${nom}`)),
  ecrire(nom: string, texte: string): Promise<void> {
    try {
      localStorage.setItem(`fichier.${nom}`, texte);
    } catch {
      // Catalogue trop gros pour le navigateur : il sera retéléchargé.
    }
    return Promise.resolve();
  },
  effacer: (nom: string) => localStorage.removeItem(`fichier.${nom}`),
};
