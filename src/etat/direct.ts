/** La télé en direct : chaîne à l’image, groupe affiché et son, partagés entre l’aperçu et le plein écran. */
import type { Catalogue, Chaine } from '@/domaine/catalogue';
import { chainesDuGroupe, type Groupe } from '@/domaine/direct';
import type { Media } from '@/domaine/seance';
import { indexer, useCatalogue } from './catalogue';
import { lecteur } from './lecteur';
import { mediaChaine } from './medias';
import { usePreferences } from './preferences';
import { chromecast, enCours, moyen } from './tele';

/** L’aperçu démarre sans le son ; une fois mis, il reste jusqu’à la fermeture de l’appli. */
let avecSon = false;
export const sonMis = () => avecSon;
export function mettreLeSon(oui: boolean) {
  avecSon = oui;
  lecteur.couperSon(!oui);
}

export const idChaine = (media: Media | undefined) => (media?.genre === 'direct' ? media.cle.slice('direct:'.length) : undefined);

/** Met cette chaîne à l’image, sur la télé si elle est connectée ; `son: false` garde le réglage actuel du son. */
export function regarder(c: Chaine, { son = true } = {}) {
  usePreferences.setState({ derniereChaine: c.id });
  const deja = idChaine(enCours().media) === c.id;
  if (moyen() === 'Chromecast') return void (deja || chromecast.envoyer(mediaChaine(c)));
  if (son) avecSon = true;
  if (deja) lecteur.couperSon(!avecSon);
  else lecteur.ouvrir(mediaChaine(c), { muet: !avecSon });
}

/** Chaîne montrée à l’ouverture : la dernière regardée, sinon la première favorite, sinon la première. */
export function chaineParDefaut(catalogue: Catalogue): Chaine | undefined {
  const { derniereChaine, chainesFavorites } = usePreferences.getState();
  const dans = (groupe: Groupe) => chainesDuGroupe(catalogue.chaines, groupe, chainesFavorites)[0];
  return indexer(catalogue).chaines.get(derniereChaine ?? '') ?? dans('favoris') ?? dans('toutes');
}

/** Groupe de chaînes affiché ; gardé d’une fois sur l’autre. */
export function useGroupe(): { groupe: Groupe; liste: Chaine[]; choisir: (g: Groupe) => void } {
  const { categories, chaines } = useCatalogue();
  const garde = usePreferences((e) => e.groupeDirect);
  const favorites = usePreferences((e) => e.chainesFavorites);
  const existe = garde === 'favoris' || garde === 'toutes' || categories.some((k) => k.id === garde);
  const groupe = garde && existe ? garde : favorites.length ? 'favoris' : 'toutes';
  return { groupe, liste: chainesDuGroupe(chaines, groupe, favorites), choisir: (g) => usePreferences.setState({ groupeDirect: g }) };
}

/** Un nom et un identifiant par groupe : favoris, toutes, puis les premières catégories du fournisseur. */
export function useGroupes(): { cle: Groupe; nom: string }[] {
  const { categories } = useCatalogue();
  const { groupe } = useGroupe();
  // Le fournisseur range ses chaînes les plus regardées en premier : on garde son ordre.
  const siennes = categories.filter((k) => k.genre === 'direct');
  const mises = siennes.slice(0, 12);
  const active = siennes.find((k) => k.id === groupe);
  if (active && !mises.includes(active)) mises.unshift(active);
  return [{ cle: 'favoris', nom: 'Favoris' }, { cle: 'toutes', nom: 'Toutes' }, ...mises.map((k) => ({ cle: k.id, nom: k.nom }))];
}
