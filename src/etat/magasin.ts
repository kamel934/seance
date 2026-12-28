/** Les fichiers vidéo gardés sur l’iPhone. */
import { requireOptionalNativeModule } from 'expo';
import { Directory, DownloadTask, File, Paths, type DownloadPauseState } from 'expo-file-system';
import type { Magasin } from '@/domaine/telechargements';

/** Absent d’Expo Go : les fichiers vont alors dans le cache, que l’iPhone ne sauvegarde pas mais peut vider. */
const sauvegarde = requireOptionalNativeModule<{ exclure: (dossier: string) => void }>('HorsSauvegarde');

let pret: Directory | undefined;
function dossier(): Directory {
  if (pret) return pret;
  const d = new Directory(sauvegarde ? Paths.document : Paths.cache, 'telechargements');
  if (!d.exists) d.create({ intermediates: true, idempotent: true });
  try {
    sauvegarde?.exclure(d.uri);
  } catch {
    // Au pire, le dossier entre dans la sauvegarde.
  }
  return (pret = d);
}

const taches = new Map<string, DownloadTask>();
/** De quoi reprendre un transfert interrompu, même après avoir fermé l’appli. Contient l’adresse : jamais sauvegardé par l’iPhone. */
const suite = (fichier: string) => new File(Paths.cache, `reprise-${fichier}.json`);
const oublierSuite = (fichier: string) => {
  const f = suite(fichier);
  if (f.exists) f.delete();
};

async function tacheDe(fichier: string, adresse: string, options: ConstructorParameters<typeof DownloadTask>[2]) {
  const f = suite(fichier);
  if (f.exists)
    try {
      const reprise = DownloadTask.fromSavable(JSON.parse(await f.text()) as DownloadPauseState, options);
      return { tache: reprise, reprise: true };
    } catch {
      oublierSuite(fichier);
    }
  return { tache: new DownloadTask(adresse, new File(dossier(), fichier), options), reprise: false };
}

export const magasin: Magasin = {
  async lancer(fichier, { adresse, entetes }, avancer) {
    const options = { headers: entetes, onProgress: ({ bytesWritten, totalBytes }: { bytesWritten: number; totalBytes: number }) => avancer(bytesWritten, totalBytes) };
    const { tache, reprise } = await tacheDe(fichier, adresse, options);
    taches.set(fichier, tache);
    try {
      const recu = await (reprise ? tache.resumeAsync() : tache.downloadAsync());
      if (recu) {
        oublierSuite(fichier);
        return 'fini';
      }
      const f = suite(fichier);
      if (!f.exists) f.create();
      await f.write(JSON.stringify(tache.savable()));
      return 'pause';
    } catch (e) {
      // Une reprise refusée par le serveur recommencera du début.
      oublierSuite(fichier);
      throw e;
    } finally {
      if (taches.get(fichier) === tache) taches.delete(fichier);
    }
  },
  pause: (fichier) => taches.get(fichier)?.pause(),
  effacer(fichier) {
    taches.get(fichier)?.cancel();
    taches.delete(fichier);
    oublierSuite(fichier);
    const f = new File(dossier(), fichier);
    if (f.exists) f.delete();
  },
  taille(fichier) {
    const f = new File(dossier(), fichier);
    return f.exists ? f.size : 0;
  },
  libre: () => Paths.availableDiskSpace,
};

export const adresseLocale = (fichier: string): string => new File(dossier(), fichier).uri;
