import * as DocumentPicker from 'expo-document-picker';
import { Decodeur } from '@/domaine/reseau';
import type { FichierChoisi } from './fichierM3u';

export async function choisirFichier(): Promise<FichierChoisi | undefined> {
  const choix = await DocumentPicker.getDocumentAsync({ type: '*/*' });
  const f = choix.assets?.[0]?.file;
  if (!f) return undefined;
  const d = new Decodeur();
  return { nom: f.name, texte: d.decoder(new Uint8Array(await f.arrayBuffer())) + d.fin() };
}
