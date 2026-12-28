/** De la fiche à la vidéo : tout ce qu’il faut savoir pour lancer une chaîne, un film ou un épisode. */
import type { Chaine, Film, Serie } from '@/domaine/catalogue';
import { adresseRejeu } from '@/domaine/lecture';
import { cle as cleReprise, type Repere } from '@/domaine/reprise';
import type { Media } from '@/domaine/seance';
import { heure, jour } from '@/domaine/temps';
import type { Programme } from '@/domaine/xtream';
import { catalogueActuel, catalogueOuvert, indexer } from './catalogue';
import { chargerFicheSerie, ficheConnue, type Episode } from './fiches';
import { usePreferences } from './preferences';
import { useSources } from './sources';
import { brancherMedias, mediaLocal } from './telechargements';
import { versionChoisie } from './versions';

const depart = (r: Repere): number => {
  const a = usePreferences.getState().avancements[cleReprise(r)];
  return a && !a.vu ? a.position : 0;
};

export const mediaChaine = (c: Chaine): Media => ({ cle: `direct:${c.id}`, genre: 'direct', titre: c.nom, image: c.logo, versions: c.versions, choisie: versionChoisie(`direct:${c.id}`, c.versions) });

export function mediaFilm(f: Film): Media {
  const repere: Repere = { genre: 'film', id: f.id, titre: f.titre, image: ficheConnue(`film:${f.id}`)?.fond ?? f.affiche };
  return { cle: `film:${f.id}`, genre: 'film', titre: f.titre, image: f.affiche, versions: f.versions, choisie: versionChoisie(`film:${f.id}`, f.versions), depart: depart(repere), repere };
}

/** « S2 É4, Le retour » */
export const nomEpisode = (e: Pick<Episode, 'saison' | 'numero' | 'titre'>) => [`S${e.saison} É${e.numero}`, e.titre].filter(Boolean).join(', ');

export function mediaEpisode(s: Serie, episodes: Episode[], saison: number, numero: number): Media | undefined {
  const i = episodes.findIndex((e) => e.saison === saison && e.numero === numero);
  const e = episodes[i];
  if (!e) return undefined;
  const fond = s.fond ?? ficheConnue(`serie:${s.id}`)?.fond;
  const reperer = (x: Episode): Repere => ({ genre: 'episode', id: s.id, titre: s.titre, image: x.image ?? fond ?? s.affiche, saison: x.saison, numero: x.numero, titreEpisode: x.titre });
  const repere = reperer(e);
  const apres = episodes[i + 1];
  return { cle: cleReprise(repere), genre: 'episode', titre: s.titre, sousTitre: nomEpisode(e), image: repere.image, versions: e.versions, choisie: versionChoisie(`serie:${s.id}`, e.versions), depart: depart(repere), repere, suivant: apres && reperer(apres) };
}

/** L’épisode d’après, prêt à être lancé. */
export function mediaSuivant({ suivant: s }: Media): Media | undefined {
  const serie = s && indexer(catalogueActuel()).series.get(s.id);
  return serie && mediaEpisode(serie, ficheConnue(`serie:${serie.id}`)?.episodes ?? [], s.saison ?? 0, s.numero ?? 0);
}

/** La vidéo que désigne cette clé, en chargeant s’il le faut les épisodes de la série. */
export async function mediaDepuisCle(cle: string): Promise<Media | undefined> {
  const [, genre, id = '', saison, numero] = /^(direct|film|serie):(.+?)(?::(\d+):(\d+))?$/.exec(cle) ?? [];
  // La télé répond parfois avant que l’iPhone ait relu son catalogue.
  await catalogueOuvert();
  const { chaines, films, series } = indexer(catalogueActuel());
  const chaine = genre === 'direct' && chaines.get(id);
  if (chaine) return mediaChaine(chaine);
  const film = genre === 'film' && films.get(id);
  if (film) return mediaFilm(film);
  const serie = genre === 'serie' && series.get(id);
  const episode = serie ? mediaEpisode(serie, (await chargerFicheSerie(serie)).episodes ?? [], Number(saison), Number(numero)) : undefined;
  return episode ?? mediaLocal(cle);
}
brancherMedias(mediaDepuisCle);

/** Un programme passé, si le fournisseur garde cette chaîne. */
export function mediaRejeu(c: Chaine, p: Programme): Media | undefined {
  const { sources } = useSources.getState();
  for (const v of c.versions) {
    const source = sources.find((s) => s.id === v.source);
    const adresse = source && v.flux ? adresseRejeu(source, v.flux, p) : undefined;
    if (adresse) return { cle: `rejeu:${c.id}@${p.debut}`, genre: 'rejeu', titre: p.titre, sousTitre: `${c.nom}, ${jour(p.debut).toLowerCase()} à ${heure(p.debut)}`, image: c.logo, versions: [v], adresse };
  }
  return undefined;
}
