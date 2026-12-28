import { Image } from 'expo-image';
import { aLaTaille, couleurBlurhash } from '@/domaine/images';

/** Couleur moyenne d’une image, lue dans son empreinte la plus courte. */
export async function couleurMoyenne(adresse: string): Promise<[number, number, number] | undefined> {
  const empreinte = await Image.generateBlurhashAsync(aLaTaille(adresse, 'vignette'), [1, 1]);
  return empreinte ? couleurBlurhash(empreinte) : undefined;
}
