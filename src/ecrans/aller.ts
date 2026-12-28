import { router } from 'expo-router';
import { moyen } from '@/etat/tele';

type Cible = { film: string } | { serie: string; saison: number; numero: number } | { chaine: string };
/** Une télé connectée reçoit la vidéo ; sinon l’iPhone la lit. */
const lire = (quoi: Cible) => router.push({ pathname: moyen() ? '/diffusion' : '/lecteur', params: { ...quoi } });

/** Tous les chemins de l’appli, au même endroit. */
export const aller = {
  film: (id: string) => router.push({ pathname: '/film/[id]', params: { id } }),
  serie: (id: string) => router.push({ pathname: '/serie/[id]', params: { id } }),
  lireFilm: (id: string) => lire({ film: id }),
  lireEpisode: (serie: string, saison: number, numero: number) => lire({ serie, saison, numero }),
  chaine: (id: string) => router.dismissTo({ pathname: '/direct', params: { chaine: id } }),
  pleinEcran: () => router.push('/plein-ecran'),
  categories: (genre: 'direct' | 'films' | 'series') => router.push({ pathname: '/categories', params: { genre } }),
  /** Revient aux onglets s’il le faut, puis ouvre la catégorie. */
  categorie: (genre: 'direct' | 'films' | 'series', id: string) => router.dismissTo({ pathname: `/${genre}`, params: { categorie: id } }),
  retour: () => (router.canGoBack() ? router.back() : router.replace('/')),
  ajouter: () => router.push({ pathname: '/sources', params: { ajouter: '1' } }),
  sources: () => router.push('/sources'),
  /** Choix de la télé, puis lecture du titre indiqué. */
  televiser: (quoi?: Cible) => router.push({ pathname: '/diffusion', params: { ...quoi } }),
  ceSoir: () => router.push('/ce-soir'),
  telechargements: () => router.push('/telechargements'),
  favoris: () => router.push('/favoris'),
  /** Ce qui est déjà ouvert, en grand. */
  lecteur: () => router.push('/lecteur'),
};
