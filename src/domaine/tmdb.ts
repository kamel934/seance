/** Fiches de TMDB : grandes images, acteurs, sagas et résumés en français. */
import { ErreurSource, type Options } from './reseau';
import { lireTitre } from './titres';
import type { Fiche } from './xtream';

export interface Acteur {
  id: number;
  nom: string;
  role?: string;
  photo?: string;
}
export interface OeuvreSaga {
  tmdb: string;
  titre: string;
  annee?: number;
  affiche?: string;
}
export interface FicheTmdb extends Fiche {
  tmdb: string;
  acteurs: Acteur[];
  saga?: { id: number; nom: string };
}
export interface EpisodeTmdb {
  numero: number;
  titre?: string;
  resume?: string;
  image?: string;
  duree?: number;
}

type Demander = (adresse: string, options?: Options) => Promise<unknown>;
type Objet = Record<string, unknown>;
const objet = (x: unknown): Objet => (x && typeof x === 'object' && !Array.isArray(x) ? (x as Objet) : {});
const liste = (x: unknown): Objet[] => (Array.isArray(x) ? x.map(objet) : []);
const texte = (x: unknown) => (typeof x === 'string' && x.trim() ? x.trim() : undefined);
const positif = (x: unknown) => (typeof x === 'number' && x > 0 ? x : undefined);
const image = (x: unknown) => (typeof x === 'string' && x.startsWith('/') ? `https://image.tmdb.org/t/p/original${x}` : undefined);
const annee = (x: unknown) => Number(/^\d{4}/.exec(texte(x) ?? '')?.[0]) || undefined;

/** Une clé de 32 signes, ou un long jeton : TMDB donne les deux, et l’utilisateur peut copier l’un ou l’autre. */
export const cleValable = (cle: string): boolean => /^[0-9a-f]{32}$/i.test(cle) || /^eyJ[\w-]+\.[\w-]+\.[\w-]+$/.test(cle);

type Genre = 'film' | 'serie';
const CHEMIN: Record<Genre, string> = { film: 'movie', serie: 'tv' };

export function creerTmdb(cle: string, demanderJson: Demander) {
  const demander = async (chemin: string, plus: Record<string, string> = {}): Promise<Objet> => {
    const jeton = cle.startsWith('eyJ');
    const parametres = new URLSearchParams({ language: 'fr-FR', ...plus, ...(jeton ? {} : { api_key: cle }) });
    return objet(await demanderJson(`https://api.themoviedb.org/3/${chemin}?${parametres.toString()}`, { delai: 8_000, ...(jeton ? { entetes: { Authorization: `Bearer ${cle}` } } : {}) }));
  };

  return {
    /** Faux si TMDB ne reconnaît pas la clé ; une panne du réseau, elle, est levée. */
    async verifier(): Promise<boolean> {
      try {
        await demander('configuration');
        return true;
      } catch (e) {
        if (e instanceof ErreurSource && e.code === 'refuse') return false;
        throw e;
      }
    },

    /** Le bon titre, la bonne année ; dans le doute, rien : une fausse fiche est pire qu’une fiche vide. */
    async trouver(genre: Genre, { titre, annee: an }: { titre: string; annee?: number }): Promise<string | undefined> {
      const voulu = lireTitre(titre).cle;
      const r = liste((await demander(`search/${CHEMIN[genre]}`, { query: titre, include_adult: 'false' })).results);
      const candidats = r.flatMap((x) => {
        const noms = [x.title, x.original_title, x.name, x.original_name].flatMap((n) => (texte(n) ? [lireTitre(texte(n) ?? '').cle] : []));
        const sortie = annee(x.release_date ?? x.first_air_date);
        const ecart = an && sortie ? Math.abs(an - sortie) : undefined;
        const exact = noms.includes(voulu);
        const proche = !exact && ecart === 0 && noms.some((n) => n.startsWith(`${voulu} `) || voulu.startsWith(`${n} `));
        if (!positif(x.id) || (!exact && !proche) || (ecart !== undefined && ecart > 1)) return [];
        return [{ id: String(x.id), rang: (exact ? 0 : 10) + (ecart ?? 2) }];
      });
      return candidats.sort((a, b) => a.rang - b.rang)[0]?.id;
    },

    async fiche(genre: Genre, id: string): Promise<FicheTmdb> {
      const equipe = genre === 'film' ? 'credits' : 'aggregate_credits';
      const r = await demander(`${CHEMIN[genre]}/${id}`, { append_to_response: `${equipe},videos`, include_video_language: 'fr,en' });
      const { cast, crew } = objet(r[equipe]);
      const videos = liste(objet(r.videos).results).filter((v) => v.site === 'YouTube' && v.type === 'Trailer' && texte(v.key));
      const saga = objet(r.belongs_to_collection);
      const auteurs = genre === 'film' ? liste(crew).filter((c) => c.job === 'Director') : liste(r.created_by);
      const fiche: FicheTmdb = {
        tmdb: id,
        resume: texte(r.overview),
        duree: positif(r.runtime) && Number(r.runtime) * 60,
        realisation: auteurs.flatMap((c) => texte(c.name) ?? []).join(', ') || undefined,
        genres: liste(r.genres).flatMap((g) => texte(g.name) ?? []),
        fond: image(r.backdrop_path),
        affiche: image(r.poster_path),
        bandeAnnonce: texte((videos.find((v) => v.iso_639_1 === 'fr') ?? videos[0])?.key),
        note: positif(r.vote_average) && Math.round(Number(r.vote_average) * 10) / 10,
        acteurs: liste(cast)
          .slice(0, 16)
          .flatMap((c) => {
            const nom = texte(c.name);
            return nom ? [{ id: Number(c.id), nom, role: texte(c.character) ?? texte(liste(c.roles)[0]?.character), photo: image(c.profile_path) }] : [];
          }),
        saga: positif(saga.id) && texte(saga.name) ? { id: Number(saga.id), nom: (texte(saga.name) ?? '').replace(/\s*[-–(]?\s*(?:la )?saga\)?$|\s*\(?collection\)?$/i, '') } : undefined,
      };
      if (!fiche.genres?.length) delete fiche.genres;
      for (const k of Object.keys(fiche) as (keyof FicheTmdb)[]) if (fiche[k] === undefined) delete fiche[k];
      return fiche;
    },

    /** Films d’une saga, dans l’ordre de sortie ; ceux qui ne sont pas encore datés ne comptent pas. */
    async saga(id: number): Promise<OeuvreSaga[]> {
      return liste((await demander(`collection/${id}`)).parts)
        .flatMap((p) => (positif(p.id) && texte(p.title) && annee(p.release_date) ? [{ tmdb: String(p.id), titre: texte(p.title) ?? '', annee: annee(p.release_date), affiche: image(p.poster_path), sortie: texte(p.release_date) ?? '' }] : []))
        .sort((a, b) => a.sortie.localeCompare(b.sortie))
        .map(({ sortie: _s, ...p }) => p);
    },

    async saison(id: string, numero: number): Promise<EpisodeTmdb[]> {
      return liste((await demander(`tv/${id}/season/${numero}`)).episodes).flatMap((e) => {
        const n = positif(e.episode_number);
        const titre = texte(e.name);
        // Sans traduction, TMDB écrit « Épisode 4 » : autant ne rien dire.
        return n ? [{ numero: n, titre: titre && !/^[ée]pisode \d+$/i.test(titre) ? titre : undefined, resume: texte(e.overview), image: image(e.still_path), duree: positif(e.runtime) && Number(e.runtime) * 60 }] : [];
      });
    },
  };
}
export type Tmdb = ReturnType<typeof creerTmdb>;

/** Les films d’une saga présents au catalogue, dans l’ordre de sortie ; un seul ne fait pas une saga. */
export function reunirSaga<F extends { cle: string; annee?: number; tmdb?: string }>(saga: readonly OeuvreSaga[], films: readonly F[]): F[] {
  const cles = new Map(saga.map((p) => [p.tmdb, lireTitre(p.titre).cle]));
  const titres = new Set(cles.values());
  const candidats = films.filter((f) => (f.tmdb && cles.has(f.tmdb)) || titres.has(f.cle));
  const trouves = saga.flatMap((p) => candidats.find((f) => f.tmdb === p.tmdb) ?? candidats.find((f) => !f.tmdb && f.cle === cles.get(p.tmdb) && (!f.annee || Math.abs(f.annee - (p.annee ?? 0)) <= 1)) ?? []);
  return trouves.length > 1 ? [...new Set(trouves)] : [];
}

/** Ce que dit TMDB passe avant ce que dit le fournisseur ; ce qui manque à l’un vient de l’autre. */
export const completerFiche = <F extends Fiche>(fournisseur: F, tmdb: FicheTmdb | undefined): F & Partial<FicheTmdb> => ({ ...fournisseur, ...tmdb });
