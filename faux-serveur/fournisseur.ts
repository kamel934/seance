/**
 * Un fournisseur IPTV inventé, aussi mal rangé qu’un vrai : préfixes, doublons 4K et VOST, lignes de décoration,
 * langues mélangées, images absentes, nombres écrits en texte. Tout est déterministe.
 */
import { CHAINES, EPISODES, FILMS, SERIES, type ChaineDemo } from './donnees.ts';

export interface Categorie {
  category_id: string;
  category_name: string;
  parent_id: number;
}
export interface Direct {
  id: number;
  nom: string;
  logo: string;
  epg: string | null;
  categorie: string;
  rejeu: number;
  chaine?: ChaineDemo;
}
export interface Video {
  id: number;
  nom: string;
  image: string;
  note: number | string;
  ajout: number;
  categorie: string;
  ext: string;
  /** Épisodes ajoutés à la dernière saison pendant un essai. */
  enPlus?: number;
  /** Titre du catalogue inventé, quand c’en est un. */
  modele?: string;
}
export type SerieFournie = Video;

const JOUR = 86_400;
/** Ajouts datés du 1er décembre 2026 et avant, pour un ordre stable. */
const DEBUT = Date.UTC(2026, 11, 1) / 1000;

/** Suite pseudo-aléatoire reproductible. */
function hasard(graine: number) {
  let a = graine;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const NOMS = 'Le Passage|La Dernière Escale|Les Ombres|Un hiver|La Maison|Le Phare|Les Enfants|Le Silence|La Promesse|Le Secret|Les Routes|Une vie|Le Retour|La Chute|Les Nuits|Le Jardin|La Traversée|Le Pari|Les Disparus|La Lettre|Le Vertige|Une ombre|Les Voisins|La Mémoire|Le Poids|Les Rives|La Saison|Le Labyrinthe|Les Témoins|La Colère'.split('|');
const SUITES = 'de Lisbonne|du nord|sans fin|d’Anna|de verre|des marées|oubliée|de sable|du lac|à l’aube|de papier|des loups|d’une autre|du silence|de fer|sous la pluie|du dernier jour|de minuit|en exil|du port|de cendre|des géants|sans retour|de Varsovie|du grand froid|d’août|des orages|de l’île|à rebours|du vent'.split('|');
const STUDIOS = 'Harbor|Winter|Silent|Broken|Golden|Midnight|Paper|Hidden|Last|Northern'.split('|');
const OBJETS = 'Road|Signal|Garden|Letters|Bridge|Station|Witness|Crown|Harvest|Summer'.split('|');

const GENRES_VOD: Record<string, string> = { Aventure: 'AVENTURE', Drame: 'DRAME', Thriller: 'THRILLER', Animation: 'ANIMATION', Famille: 'FAMILLE', Action: 'ACTION', 'Science-fiction': 'SCIENCE FICTION', Comédie: 'COMEDIE', Horreur: 'EPOUVANTE HORREUR', Documentaire: 'DOCUMENTAIRES' };
const GENRES_SERIES = ['DRAME', 'POLICIER', 'SCIENCE FICTION', 'AVENTURE', 'THRILLER', 'COMEDIE'];

export function creerFournisseur(volume: number) {
  const rnd = hasard(20261228);
  const categories = { live: [] as Categorie[], vod: [] as Categorie[], series: [] as Categorie[] };
  const cat = (ou: keyof typeof categories, nom: string) => {
    const deja = categories[ou].find((c) => c.category_name === nom);
    if (deja) return deja.category_id;
    const id = String((ou === 'live' ? 1 : ou === 'vod' ? 200 : 400) + categories[ou].length);
    categories[ou].push({ category_id: id, category_name: nom, parent_id: 0 });
    return id;
  };

  // ── Direct ──
  const direct: Direct[] = [];
  let n = 1000;
  const groupes: Record<string, string> = { Généralistes: 'FR| GENERALISTES', Sport: 'FR| SPORT', Cinéma: 'FR| CINEMA', Infos: 'FR| INFOS', Enfants: 'FR| ENFANTS', Découverte: 'FR| DECOUVERTE', Musique: 'FR| MUSIQUE' };
  for (const [groupe, nomCategorie] of Object.entries(groupes)) {
    const chaines = CHAINES.filter((c) => c.groupes[0] === groupe).sort((a, b) => a.numero - b.numero);
    if (!chaines.length) continue;
    direct.push({ id: ++n, nom: `##### ${nomCategorie.slice(4)} #####`, logo: '', epg: null, categorie: cat('live', nomCategorie), rejeu: 0 });
    for (const c of chaines) {
      const commun = { logo: c.logo, epg: `${c.id}.fr`, rejeu: c.numero % 3 === 0 ? 7 : 0, chaine: c };
      direct.push({ id: ++n, nom: `FR: ${c.nom.toUpperCase()} FHD`, categorie: cat('live', nomCategorie), ...commun });
      direct.push({ id: ++n, nom: `FR: ${c.nom.toUpperCase()} HD`, categorie: cat('live', nomCategorie), ...commun });
      if (c.numero % 2) direct.push({ id: ++n, nom: `FR: ${c.nom.toUpperCase()} 4K`, categorie: cat('live', `${nomCategorie} 4K`), ...commun });
    }
  }
  for (let i = 1; i <= Math.min(900, Math.round(volume / 8)); i++) {
    const [pays, groupe] = [['UK| ENTERTAINMENT', 'UK'], ['AR| SPORTS', 'AR'], ['DE| KINO', 'DE'], ['FR| REGIONALES', 'FR'], ['ES| DEPORTES', 'ES']][i % 5] as [string, string];
    direct.push({ id: ++n, nom: `${groupe}: ${groupe === 'FR' ? 'REGION' : 'CHANNEL'} ${i}${i % 4 ? ' HD' : ''}`, logo: i % 3 ? '' : 'absente', epg: null, categorie: cat('live', pays), rejeu: 0 });
  }
  direct.push({ id: ++n, nom: 'XXX: Nuit rose', logo: '', epg: null, categorie: cat('live', 'XXX | ADULTS'), rejeu: 0 });

  // ── Films ──
  const films: Video[] = [];
  n = 50_000;
  const nouveautes = cat('vod', 'FR| FILMS NOUVEAUTES');
  FILMS.forEach((f, i) => {
    const genre = cat('vod', `FR| FILMS ${GENRES_VOD[f.genres[0] ?? ''] ?? 'DIVERS'}`);
    const base = { image: f.affiche ?? '', note: i % 2 ? String(f.note) : f.note, modele: f.id };
    const vost = f.badges.includes('VOST');
    films.push({ id: ++n, nom: `${vost ? 'VOSTFR' : 'FR'} - ${f.titre} (${f.annee})`, ajout: DEBUT - i * JOUR, categorie: vost ? cat('vod', 'FR| FILMS VOSTFR') : f.annee === 2026 ? nouveautes : genre, ext: 'mp4', ...base });
    if (f.badges.includes('4K')) films.push({ id: ++n, nom: `4K-FR - ${f.titre} (${f.annee})`, ajout: DEBUT - i * JOUR, categorie: cat('vod', 'FR| FILMS 4K'), ext: 'mkv', ...base });
    if (!vost) films.push({ id: ++n, nom: `${f.titre} (${f.annee}) VOSTFR`, ajout: DEBUT - i * JOUR - 3600, categorie: cat('vod', 'FR| FILMS VOSTFR'), ext: 'mkv', ...base });
    if (f.annee === 2026 && !vost) films.push({ id: ++n, nom: `|FR| ${f.titre.toUpperCase()} (${f.annee}) FHD`, ajout: DEBUT - i * JOUR, categorie: genre, ext: 'mp4', ...base });
  });
  const genresVod = Object.values(GENRES_VOD);
  for (let i = 0; i < volume; i++) {
    const francais = rnd() < 0.7;
    const titre = francais ? `${NOMS[Math.floor(rnd() * NOMS.length)]} ${SUITES[Math.floor(rnd() * SUITES.length)]}` : `${STUDIOS[Math.floor(rnd() * STUDIOS.length)]} ${OBJETS[Math.floor(rnd() * OBJETS.length)]} ${1 + Math.floor(rnd() * 40)}`;
    const annee = 1975 + Math.floor(rnd() * 51);
    const genre = genresVod[Math.floor(rnd() * genresVod.length)] as string;
    films.push({ id: ++n, nom: `${francais ? 'FR' : 'EN'} - ${titre} (${annee})${rnd() < 0.2 ? ' 4K' : ''}`, image: rnd() < 0.05 ? 'absente' : '', note: rnd() < 0.3 ? '' : (4 + rnd() * 5).toFixed(1), ajout: DEBUT - (30 + i) * JOUR, categorie: cat('vod', francais ? `FR| FILMS ${genre}` : `EN| MOVIES ${genre}`), ext: rnd() < 0.5 ? 'mp4' : 'mkv' });
  }
  films.push({ id: ++n, nom: 'XXX - Film pour adultes', image: '', note: '', ajout: DEBUT, categorie: cat('vod', 'XXX | ADULTS'), ext: 'mp4' });

  // ── Séries ──
  const series: SerieFournie[] = [];
  n = 9000;
  SERIES.forEach((s, i) => {
    const genre = cat('series', `FR| SERIES ${(s.genres[0] ?? '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toUpperCase().replace('-', ' ')}`);
    const base = { image: s.affiche ?? '', note: s.note, ajout: DEBUT - i * JOUR, ext: 'mp4', modele: s.id };
    series.push({ id: ++n, nom: `FR - ${s.titre} (${s.annee})`, categorie: genre, ...base });
    if (s.badges.includes('4K')) series.push({ id: ++n, nom: `${s.titre} (${s.annee}) VOSTFR`, categorie: cat('series', 'FR| SERIES VOSTFR'), ...base, ajout: base.ajout - 60 });
  });
  for (let i = 0; i < Math.round(volume / 5); i++) {
    const titre = `${NOMS[Math.floor(rnd() * NOMS.length)]} ${SUITES[Math.floor(rnd() * SUITES.length)]}`;
    series.push({ id: ++n, nom: `FR - ${titre} (${2000 + Math.floor(rnd() * 26)})`, image: '', note: '', ajout: DEBUT - (40 + i) * JOUR, categorie: cat('series', `FR| SERIES ${GENRES_SERIES[i % GENRES_SERIES.length]}`), ext: 'mkv' });
  }

  return { categories, direct, films, series };
}
export type Fournisseur = ReturnType<typeof creerFournisseur>;

export interface Passage {
  debut: number;
  fin: number;
  titre: string;
  resume: string;
}

/** Programmes d’une chaîne, en boucle, en secondes. Le premier vient de commencer quelle que soit l’heure : un essai ne dépend pas du moment de la journée. */
export function programmesDe(c: ChaineDemo, maintenant: number, jours = 3): Passage[] {
  const boucle = c.programmes.reduce((n, [, duree]) => n + duree * 60, 0);
  const debut = maintenant - (maintenant % 1800) - ((c.numero * 7) % 20) * 60;
  let t = debut - Math.ceil(JOUR / boucle) * boucle;
  const fin = debut + jours * JOUR;
  const resultat: Passage[] = [];
  for (let i = 0; t < fin; i++) {
    const [titre, duree] = c.programmes[i % c.programmes.length] as [string, number];
    resultat.push({ debut: t, fin: t + duree * 60, titre, resume: `${titre}, sur ${c.nom}.` });
    t += duree * 60;
  }
  return resultat;
}

export interface EpisodeFourni {
  id: string;
  saison: number;
  numero: number;
  titre: string;
  duree: number;
  resume: string;
  image: string;
}

export function episodesDe(serie: SerieFournie): EpisodeFourni[] {
  const modele = SERIES.find((s) => s.id === serie.modele);
  const saisons = modele?.saisons ?? 1 + (serie.id % 3);
  const resultat: EpisodeFourni[] = [];
  for (let s = 1; s <= saisons; s++)
    for (let e = 1; e <= 8 + (s === saisons ? (serie.enPlus ?? 0) : 0); e++) {
      const ecrit = modele?.id === 'maree' ? EPISODES[s - 1]?.[e - 1] : undefined;
      resultat.push({
        id: String(serie.id * 1000 + s * 20 + e),
        saison: s,
        numero: e,
        titre: `${serie.nom} - S${String(s).padStart(2, '0')}E${String(e).padStart(2, '0')}${ecrit ? ` - ${ecrit.titre}` : ''}`,
        duree: ecrit?.duree ?? 44 + ((e * 7 + s) % 12),
        resume: ecrit?.resume ?? '',
        image: modele?.id === 'maree' ? `e-${((e + 4) % 8) + 1}` : (modele?.fond ?? ''),
      });
    }
  return resultat;
}
