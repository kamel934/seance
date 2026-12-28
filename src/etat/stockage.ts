import AsyncStorage from '@react-native-async-storage/async-storage';
import { File, Paths } from 'expo-file-system';
import * as SecureStore from 'expo-secure-store';
import { createJSONStorage } from 'zustand/middleware';

/** Réglages, favoris, reprises. */
export const reglages = () => createJSONStorage(() => AsyncStorage);

/** Codes d’accès : dans le trousseau de l’iPhone, chiffrés. */
export const secrets = {
  lire: (cle: string) => SecureStore.getItemAsync(cle),
  ecrire: (cle: string, valeur: string) => SecureStore.setItemAsync(cle, valeur),
  effacer: (cle: string) => SecureStore.deleteItemAsync(cle),
};

/** Listes M3U importées. Leurs adresses contiennent souvent des codes : ce rangement-là n’entre pas dans les sauvegardes de l’iPhone. */
export const listes = {
  lire: (nom: string) => AsyncStorage.getItem(nom),
  ecrire: (nom: string, texte: string) => AsyncStorage.setItem(nom, texte),
  effacer: (nom: string) => AsyncStorage.removeItem(nom),
};

/** Catalogues et guides : des copies retéléchargeables, dans le cache, que l’iPhone ne sauvegarde pas non plus. */
export const fichiers = {
  async lire(nom: string): Promise<string | null> {
    const f = new File(Paths.cache, nom);
    return f.exists ? f.text() : null;
  },
  async ecrire(nom: string, texte: string): Promise<void> {
    const f = new File(Paths.cache, nom);
    if (!f.exists) f.create();
    await f.write(texte);
  },
  effacer(nom: string): void {
    const f = new File(Paths.cache, nom);
    if (f.exists) f.delete();
  },
};
