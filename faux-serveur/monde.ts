/**
 * Le catalogue d’un grand fournisseur : des dizaines de pays rangés « EU | FRANCE SPORTS FHD », des films dans toutes les langues.
 * Les noms de chaînes, de films et de programmes sont inventés ; seule la façon de les ranger est vraie.
 */
import { CHAINES, type ChaineDemo } from './donnees.ts';
import { creerFournisseur, type Fournisseur } from './fournisseur.ts';

const mots = (s: string) => s.split('|');

/** Identifiant du logo et nom. */
const MARQUES = mots('belvedere Belvédère|galop Galop|tilleul Tilleul|rivage Rivage|azimut Azimut|cap7 Cap 7|pixel Pixel|brume Brume|lune Lune|orage Orage|kiosque Kiosque|safran Safran|boreal Boréal|mistral Mistral|tandem Tandem|fugue Fugue|comete Comète|echo Écho|prisme Prisme|delta4 Delta 4|canopee Canopée|rubis Rubis|totem Totem|atlas Atlas 1|parallele Parallèle|nacre Nacre|ruche Ruche|sirocco Sirocco|palmier Palmier|cypres Cyprès|bazar Bazar|dune Dune|oasis Oasis|kora Kora|savane Savane|baobab Baobab|griot Griot|condor Condor|andes Andes|erable Érable|union Union 5|lotus Lotus|jade Jade|bambou Bambou|mousson Mousson').map((m) => {
  const [id = '', ...nom] = m.split(' ');
  return { id, nom: nom.join(' ') };
});
const SPORTS = mots('arene Arène|tribune Tribune|podium Podium').map((m) => m.split(' ') as [string, string]);

const EMISSIONS: Record<string, string[]> = {
  sport: mots('Marseille – Lyon|Le débrief|Lille – Nantes|Rennes – Lens|Cyclisme, le col du soir|Basket, Dijon – Nantes|Tennis, demi-finale|Le grand résumé|Boxe, la soirée|Rugby, Toulon – Brive'),
  cinema: mots('Le Dernier Méridien|Périhélie|La Veilleuse|Rue des Lampions|Sans escale|Chambre 9|Le Dernier Wagon|Sonar|Minuit moins une|Nom de code Hiver'),
  infos: mots('Le journal|La météo|Grand angle|Cap monde|Le débat du soir|La matinale|L’invité|Revue de presse'),
  enfants: mots('Capitaine Pamplemousse|Petits robots|Boulon|Bonne nuit|Les Copains du toit|Zoé et la fusée'),
  decouverte: mots('Le Chant des profondeurs|Volcans|Forêts du Nord|La nuit des satellites|Phares du bout du monde|Recettes de nuit'),
  musique: mots('Sessions|Nuit d’hiver, le concert|Piano la nuit|Clips|Le top du soir'),
  general: mots('Terminus Nord|Le grand quiz|Quart de nuit|Les Marées|La table d’Inès|Le journal|Les Vignes hautes|Colocs|Brigade des canaux|Météo'),
};
const genreDe = (theme: string) => (/SPORT|LIGUE|MATCH|EVENT|PPV/.test(theme) ? 'sport' : /CINE|MOVIE|FILM/.test(theme) ? 'cinema' : /NEWS|INFO/.test(theme) ? 'infos' : /KIDS|ENFANT|CARTOON/.test(theme) ? 'enfants' : /DOC|DECOUV|CUISINE/.test(theme) ? 'decouverte' : /MUSI|RADIO/.test(theme) ? 'musique' : 'general');

const PAYS: [prefixe: string, pays: string, themes: string][] = [
  ['VIP', '', 'SOIREES DE MATCHS|PPV EVENTS|CINEMA 4K|SPORTS 8K|GALAS|CONCERTS'],
  ['24/7', '', 'SERIES FR|SERIES EN|CARTOONS|MOVIES|COMEDY|DOCUMENTARY'],
  ['EU', 'FRANCE', 'GENERALES 4K|GENERALES FHD|GENERALES HD|SPORTS 4K|SPORTS FHD|LIGUE DU SOIR|CINEMA 4K|CINEMA FHD|SERIES FHD|ENFANTS|INFOS|DECOUVERTE|CUISINE|MUSIQUE|REGIONS|OUTRE MER|RADIOS|REDIFFUSIONS'],
  ['EU', 'BELGIUM', 'FHD|HD|SPORTS|KIDS'], ['EU', 'SWITZERLAND', 'FHD|SPORTS|NEWS'], ['EU', 'LUXEMBOURG', 'FHD|HD'],
  ['EU', 'SPAIN', 'GENERAL FHD|SPORTS FHD|MOVIES|KIDS|DOCUMENTARY|NEWS|REGIONAL'], ['EU', 'PORTUGAL', 'GENERAL FHD|SPORTS FHD|MOVIES|KIDS'],
  ['EU', 'ITALY', 'GENERAL FHD|SPORTS FHD|MOVIES|KIDS|DOCUMENTARY|NEWS'], ['EU', 'GERMANY', 'GENERAL FHD|SPORTS FHD|MOVIES|KIDS|DOCUMENTARY|NEWS|REGIONAL'],
  ['EU', 'AUSTRIA', 'FHD|SPORTS'], ['EU', 'NETHERLANDS', 'GENERAL FHD|SPORTS FHD|MOVIES|KIDS'], ['EU', 'UK', 'ENTERTAINMENT FHD|SPORTS FHD|MOVIES|KIDS|DOCUMENTARY|NEWS|MUSIC|EVENTS'],
  ['EU', 'IRELAND', 'FHD|SPORTS'], ['EU', 'POLAND', 'GENERAL FHD|SPORTS FHD|MOVIES|KIDS'], ['EU', 'SWEDEN', 'GENERAL FHD|SPORTS FHD|MOVIES'], ['EU', 'NORWAY', 'GENERAL FHD|SPORTS FHD'], ['EU', 'DENMARK', 'GENERAL FHD|SPORTS FHD'],
  ['EU', 'FINLAND', 'FHD|SPORTS'], ['EU', 'GREECE', 'GENERAL FHD|SPORTS FHD|MOVIES'], ['EU', 'ALBANIA', 'GENERAL FHD|SPORTS FHD|MOVIES|KIDS'], ['EU', 'ROMANIA', 'GENERAL FHD|SPORTS FHD|MOVIES'], ['EU', 'BULGARIA', 'FHD|SPORTS'],
  ['EU', 'CROATIA', 'FHD|SPORTS'], ['EU', 'SERBIA', 'FHD|SPORTS'], ['EU', 'HUNGARY', 'FHD|SPORTS'], ['EU', 'TURKEY', 'GENERAL FHD|SPORTS FHD|MOVIES|KIDS|NEWS'],
  ['AR', '', 'SPORTS 4K|SPORTS FHD|MOVIES|SERIES|KIDS|NEWS|RELIGION|MUSIC|EGYPT|LEBANON|SYRIA|IRAQ|JORDAN|KUWAIT|QATAR|EMIRATES|OMAN|YEMEN'],
  ['AF', '', 'ALGERIA|MOROCCO|TUNISIA|SENEGAL|MALI|IVORY COAST|CAMEROON|GABON|CONGO|GUINEA|TOGO|BENIN|NIGERIA|GHANA|KENYA'],
  ['AM', 'USA', 'ENTERTAINMENT FHD|SPORTS FHD|MOVIES|KIDS|NEWS|LOCALS'], ['AM', 'CANADA', 'FHD|QUEBEC FHD|SPORTS'], ['AM', 'BRAZIL', 'GENERAL FHD|SPORTS FHD|MOVIES'], ['AM', 'MEXICO', 'FHD|SPORTS'], ['AM', 'ARGENTINA', 'FHD|SPORTS'], ['AM', 'HAITI', 'FHD|MUSIC'], ['AM', 'COLOMBIA', 'FHD|SPORTS'],
  ['AS', 'INDIA', 'GENERAL FHD|SPORTS FHD|MOVIES|MUSIC'], ['AS', 'PAKISTAN', 'FHD|SPORTS'], ['AS', 'JAPAN', 'FHD|KIDS'], ['AS', 'KOREA', 'FHD|MUSIC'], ['AS', 'CHINA', 'FHD|NEWS'], ['AS', 'VIETNAM', 'FHD|MOVIES'], ['AS', 'THAILAND', 'FHD|SPORTS'],
];
/** Le sigle devant les chaînes d’un pays. */
const SIGLES: Record<string, string> = { FRANCE: 'FR', BELGIUM: 'BE', SWITZERLAND: 'CH', LUXEMBOURG: 'LU', SPAIN: 'ES', PORTUGAL: 'PT', ITALY: 'IT', GERMANY: 'DE', AUSTRIA: 'AT', NETHERLANDS: 'NL', UK: 'UK', IRELAND: 'IE', POLAND: 'PL', SWEDEN: 'SE', NORWAY: 'NO', DENMARK: 'DK', FINLAND: 'FI', GREECE: 'GR', ALBANIA: 'AL', ROMANIA: 'RO', BULGARIA: 'BG', CROATIA: 'HR', SERBIA: 'RS', HUNGARY: 'HU', TURKEY: 'TR', USA: 'US', CANADA: 'CA', BRAZIL: 'BR', MEXICO: 'MX', ARGENTINA: 'AR', HAITI: 'HT', COLOMBIA: 'CO', INDIA: 'IN', PAKISTAN: 'PK', JAPAN: 'JP', KOREA: 'KR', CHINA: 'CN', VIETNAM: 'VN', THAILAND: 'TH' };

const AFFICHES = mots('Rue des Lampions|Le Col du Diable|Sans escale|Vingt-trois heures|La Fille du port|Contre le vent|Le Dernier Wagon|Poussière d’or|Chambre 9|L’Été des orages|Nom de code Hiver|Les Naufragés de l’Est|Trois minutes de silence|La Nuit des cerfs-volants|Le Prix du sel|Un train pour Oslo|The Long Harbor|Cold Meridian|Paper Kings|Midnight Orchard|The Last Signal|Broken Compass|Silver Lake|Northbound|The Quiet Station|Red Lantern|Glass Harbor|Hollow Road|La casa del viento|El último faro|Noche en Sevilla|Tierra seca|Los hijos del río|Cuatro estaciones|Il porto nascosto|Notte a Trieste|La valle dei lupi|Mare d’inverno|Sahra|Laylat al-Bahr|Bab el Nour|Al Tariq|Qamar|Rih|Der stille Fluss|Nordlicht|Die letzte Brücke|Schattenspiel');
/** Préfixe, catégories, première affiche et nombre d’affiches. */
const VIDEOTHEQUES: [string, string, number, number][] = [
  ['FR', 'NOUVEAUTES 2026|ACTION|COMEDIE|DRAME|THRILLER|FAMILLE|SCIENCE FICTION|HORREUR|DOCUMENTAIRE|CLASSIQUES|NOEL|4K', 0, 16],
  ['EN', 'NEW RELEASES|ACTION|COMEDY|DRAMA|THRILLER|HORROR|4K', 16, 12], ['ES', 'ESTRENOS|ACCION|COMEDIA|DRAMA', 28, 6], ['IT', 'NOVITA|COMMEDIA|DRAMMA', 34, 4], ['AR', 'NEW MOVIES|DRAMA|COMEDY', 38, 6], ['DE', 'NEUHEITEN|KRIMI|KOMODIE', 44, 4],
];

export function creerMonde(volume: number): Fournisseur {
  const f = creerFournisseur(volume);
  // ── Direct : les catégories d’origine laissent la place à celles de tous les pays. ──
  f.categories.live = [];
  f.direct = [];
  let n = 100_000;
  let tour = 0;
  for (const [prefixe, pays, themes] of PAYS) {
    for (const theme of mots(themes)) {
      const id = String(1 + f.categories.live.length);
      f.categories.live.push({ category_id: id, category_name: `${prefixe} | ${[pays, theme].filter(Boolean).join(' ')}`, parent_id: 0 });
      const genre = genreDe(theme);
      const sigle = SIGLES[pays] ?? (prefixe === '24/7' ? '24/7' : prefixe);
      const definition = /4K|8K|FHD|HD/.exec(theme)?.[0] ?? 'FHD';
      f.direct.push({ id: ++n, nom: `##### ${[pays, theme].filter(Boolean).join(' ')} #####`, logo: '', epg: null, categorie: id, rejeu: 0 });
      // Les chaînes dessinées d’abord, chez elles : en France.
      const duPays = pays === 'FRANCE' ? CHAINES.filter((c) => genreDe(c.groupes[0] === 'Découverte' ? 'DECOUV' : (c.groupes[0] ?? '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toUpperCase()) === genre).sort((a, b) => a.numero - b.numero) : [];
      for (const c of duPays) f.direct.push({ id: ++n, nom: `${sigle}: ${c.nom.toUpperCase()} ${definition}`, logo: c.logo, epg: `${c.id}.fr`, categorie: id, rejeu: c.numero % 3 === 0 ? 7 : 0, chaine: c });
      const combien = 8 + ((tour * 13) % 44);
      for (let i = 0; i < combien; i++) {
        const [marque, nom] = genre === 'sport' ? (SPORTS[(i + tour) % 3] as [string, string]) : (({ id, nom }) => [id, nom] as [string, string])(MARQUES[(i + tour * 5) % MARQUES.length] as { id: string; nom: string });
        const suite = genre === 'sport' ? ` ${1 + Math.floor(i / 3)}` : i >= MARQUES.length ? ' 2' : '';
        const titres = EMISSIONS[genre] ?? [];
        const chaine: ChaineDemo = { id: `${sigle}${tour}-${i}`, nom: nom + suite, numero: i + tour, logo: `m-${marque}`, teinte: '#333', groupes: [], favorite: false, programmes: [0, 1, 2, 3, 4].map((k) => [titres[(i * 3 + k + tour) % titres.length] ?? 'Programme', [55, 30, 110, 45, 25][(k + i) % 5] ?? 30]) };
        // Une chaîne sur dix n’a pas de logo, une sur six pas de guide.
        const sansGuide = i % 6 === 5;
        f.direct.push({ id: ++n, nom: `${sigle}: ${chaine.nom.toUpperCase()} ${definition}`, logo: i % 10 === 9 ? '' : chaine.logo, epg: sansGuide ? null : `${chaine.id}.tv`, categorie: id, rejeu: i % 4 === 0 ? 7 : 0, ...(sansGuide ? {} : { chaine }) });
      }
      // Une chaîne en H.265 : son HLS ne donne que le son sur un iPhone.
      if (pays === 'FRANCE' && theme === 'DECOUVERTE') f.direct.push({ id: ++n, nom: 'FR: VERTIGE HEVC', logo: 'm-azimut', epg: null, categorie: id, rejeu: 0 });
      tour++;
    }
  }
  f.categories.live.push({ category_id: '999', category_name: '+18 | ADULTS', parent_id: 0 });
  f.direct.push({ id: ++n, nom: 'XXX: Nuit rose', logo: '', epg: null, categorie: '999', rejeu: 0 });

  // ── Films : ceux du faux fournisseur, plus une vidéothèque par langue. ──
  const DEBUT = Date.UTC(2026, 11, 1) / 1000;
  for (const [prefixe, categories, debut, nombre] of VIDEOTHEQUES)
    mots(categories).forEach((nom, k) => {
      const id = String(600 + f.categories.vod.length);
      f.categories.vod.push({ category_id: id, category_name: `${prefixe} | ${nom}`, parent_id: 0 });
      for (let i = 0; i < nombre; i++) {
        if ((i + k) % 3 === 0 && k > 0) continue;
        const j = debut + ((i + k * 3) % nombre);
        f.films.push({ id: ++n, nom: `${prefixe} - ${AFFICHES[j]} (${2026 - (j % 9)})${/4K/.test(nom) ? ' 4K' : ''}`, image: `b-${String(j + 1).padStart(2, '0')}`, note: (5.2 + ((j * 7) % 38) / 10).toFixed(1), ajout: DEBUT - (i + k * 2) * 86_400 - 7200, categorie: id, ext: i % 2 ? 'mkv' : 'mp4' });
      }
    });
  return f;
}
