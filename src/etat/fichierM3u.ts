import * as DocumentPicker from 'expo-document-picker';
import { File } from 'expo-file-system';
import { Decodeur } from '@/domaine/reseau';

export interface FichierChoisi {
  nom: string;
  texte: string;
}

/** Ouvre l’app Fichiers et lit la liste choisie. */
export async function choisirFichier(): Promise<FichierChoisi | undefined> {
  const choix = await DocumentPicker.getDocumentAsync({ type: '*/*', copyToCacheDirectory: true });
  const f = choix.assets?.[0];
  if (!f) return undefined;
  const copie = new File(f.uri);
  const d = new Decodeur();
  const texte = d.decoder(await copie.bytes()) + d.fin();
  copie.delete();
  return { nom: f.name, texte };
}
