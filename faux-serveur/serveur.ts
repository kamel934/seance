/**
 * Faux serveur Xtream Codes et M3U, pour essayer l’appli sans compte ni vrai fournisseur.
 *   node faux-serveur/serveur.ts [port] [nombre de films en plus] [monde]
 * « monde » donne le catalogue d’un grand fournisseur, avec tous les pays.
 * Compte : utilisateur « demo », mot de passe « secret ».
 */
import { createWriteStream, existsSync, readdirSync, readFileSync } from 'node:fs';
import { createServer, type IncomingMessage, type ServerResponse } from 'node:http';
import { join } from 'node:path';
import { gzipSync } from 'node:zlib';
import { FILMS, SERIES } from './donnees.ts';
import { creerFournisseur, episodesDe, programmesDe, type Passage } from './fournisseur.ts';
import { fabriquerMkv } from './mkv.ts';
import { creerMonde } from './monde.ts';

const ICI = import.meta.dirname;
const IMAGES = join(ICI, 'images');
const VIDEO = join(ICI, 'video');
const b64 = (s: string) => Buffer.from(s, 'utf8').toString('base64');
const deux = (n: number) => String(n).padStart(2, '0');
const texteDate = (s: number) => {
  const d = new Date(s * 1000);
  return `${d.getFullYear()}-${deux(d.getMonth() + 1)}-${deux(d.getDate())} ${deux(d.getHours())}:${deux(d.getMinutes())}:${deux(d.getSeconds())}`;
};

export interface Options {
  port?: number;
  hote?: string;
  /** Nombre de films ajoutés au catalogue inventé. */
  volume?: number;
  /** Tous les pays, comme chez un grand fournisseur. */
  monde?: boolean;
  /** Écrit chaque vidéo demandée, avec l’heure. */
  bavard?: boolean;
}

export async function demarrer({ port = 0, hote = '127.0.0.1', volume = 60, monde = false, bavard = false }: Options = {}) {
  const f = monde ? creerMonde(volume) : creerFournisseur(volume);
  /** Toutes les adresses demandées, pour vérifier ce que l’appli fait vraiment. */
  const journal: string[] = [];
  /** Adresses mises en panne pendant un test. */
  const pannes = new Set<string>();
  /** Le compte « demo », modifiable pendant un test. */
  const compte = { fin: Date.UTC(2027, 2, 14, 12) / 1000 };
  /** Quand chaque chaîne a donné sa dernière liste, pour le compte « lent ». */
  const listes = new Map<string, number>();

  const segments = existsSync(join(VIDEO, 'direct.json')) ? (JSON.parse(readFileSync(join(VIDEO, 'direct.json'), 'utf8')) as { fichier: string; duree: number }[]) : [];

  function repondre(res: ServerResponse, code: number, corps: string | Buffer, type = 'application/json; charset=utf-8') {
    res.writeHead(code, { 'content-type': type, 'content-length': Buffer.byteLength(corps) });
    res.end(corps);
  }

  /** Tout ce que l’on sert reste en mémoire : sur une machine d’essai débordée, attendre le disque figeait le serveur plus de vingt secondes. */
  const gardes = new Map<string, Buffer | undefined>();
  function lire(chemin: string): Buffer | undefined {
    if (!gardes.has(chemin)) gardes.set(chemin, existsSync(chemin) ? readFileSync(chemin) : undefined);
    return gardes.get(chemin);
  }
  /** Pour la même raison, le journal s’écrit sans que personne l’attende. */
  const sortie = bavard ? createWriteStream('', { fd: 1, autoClose: false }) : undefined;
  const noter = (...x: (string | undefined)[]) => void sortie?.write(`${x.join(' ')}\n`);

  function fichier(req: IncomingMessage, res: ServerResponse, corps: Buffer | undefined, type: string) {
    if (!corps) return repondre(res, 404, 'introuvable', 'text/plain');
    const taille = corps.length;
    const m = /bytes=(\d*)-(\d*)/.exec(req.headers.range ?? '');
    const debut = m?.[1] ? Number(m[1]) : m?.[2] ? taille - Number(m[2]) : 0;
    const fin = m?.[1] && m[2] ? Math.min(Number(m[2]), taille - 1) : taille - 1;
    if (debut > fin) {
      res.writeHead(416, { 'content-range': `bytes */${taille}` });
      return res.end();
    }
    res.writeHead(m ? 206 : 200, { 'content-type': type, 'accept-ranges': 'bytes', 'content-length': fin - debut + 1, ...(m ? { 'content-range': `bytes ${debut}-${fin}/${taille}` } : {}) });
    res.end(req.method === 'HEAD' ? undefined : corps.subarray(debut, fin + 1));
  }

  /** Le film de démonstration en MKV, fabriqué une seule fois. */
  let mkv: Buffer | undefined;
  function filmMkv(): Buffer | undefined {
    const film = lire(join(VIDEO, 'film.mp4'));
    return (mkv ??= film && fabriquerMkv(film));
  }

  /** Direct d’un seul tenant, comme chez les fournisseurs sans HLS : quelques secondes d’avance, puis au rythme de la vidéo. */
  function directContinu(req: IncomingMessage, res: ServerResponse) {
    res.writeHead(200, { 'content-type': 'video/mp2t' });
    if (req.method === 'HEAD' || !segments.length) return res.end();
    let n = 0;
    let suite: NodeJS.Timeout | undefined;
    const envoyer = () => {
      const s = segments[n++ % segments.length];
      if (!s || res.destroyed) return;
      res.write(lire(join(VIDEO, s.fichier)) ?? '');
      suite = setTimeout(envoyer, n < 3 ? 0 : s.duree * 1000);
    };
    res.on('close', () => clearTimeout(suite));
    envoyer();
  }

  /** Le même segment, dont l’image est annoncée en H.265 : en HLS, l’iPhone n’en lit alors que le son. */
  function enH265(ts: Buffer): Buffer {
    const b = Buffer.from(ts);
    const saut = (o: number) => 4 + ((b[o + 3] ?? 0) & 0x20 ? 1 + (b[o + 4] ?? 0) : 0);
    let table = -1;
    for (let o = 0; o + 188 <= b.length; o += 188) {
      const pid = b.readUInt16BE(o + 1) & 0x1fff;
      if (!((b[o + 1] ?? 0) & 0x40) || (pid !== 0 && pid !== table)) continue;
      const s = o + saut(o) + 1 + (b[o + saut(o)] ?? 0);
      if (pid === 0) table = b.readUInt16BE(s + 10) & 0x1fff;
      else {
        const fin = s + 3 + (b.readUInt16BE(s + 1) & 0xfff) - 4;
        for (let i = s + 12 + (b.readUInt16BE(s + 10) & 0xfff); i < fin; i += 5 + (b.readUInt16BE(i + 3) & 0xfff)) if (b[i] === 0x1b) b[i] = 0x24;
        let crc = 0xffffffff;
        for (let i = s; i < fin; i++) {
          crc ^= (b[i] ?? 0) << 24;
          for (let k = 0; k < 8; k++) crc = crc & 0x80000000 ? (crc << 1) ^ 0x04c11db7 : crc << 1;
        }
        b.writeUInt32BE(crc >>> 0, fin);
      }
    }
    return b;
  }

  /** Direct sans fin : les mêmes segments en boucle, avec une fenêtre glissante. */
  function playlistDirect(base: string, dossier = 'hls'): string {
    const total = segments.reduce((s, x) => s + x.duree, 0);
    const t = Date.now() / 1000;
    const boucles = Math.floor(t / total);
    let reste = t - boucles * total;
    let i = 0;
    while (i < segments.length - 1 && reste > (segments[i]?.duree ?? 0)) reste -= segments[i++]?.duree ?? 0;
    const dernier = boucles * segments.length + i;
    const lignes = ['#EXTM3U', '#EXT-X-VERSION:3', `#EXT-X-TARGETDURATION:${Math.ceil(Math.max(...segments.map((s) => s.duree)))}`, `#EXT-X-MEDIA-SEQUENCE:${dernier - 5}`, `#EXT-X-DISCONTINUITY-SEQUENCE:${Math.floor((dernier - 5) / segments.length)}`];
    for (let k = dernier - 5; k <= dernier; k++) {
      const s = segments[((k % segments.length) + segments.length) % segments.length];
      if (!s) continue;
      if (k % segments.length === 0) lignes.push('#EXT-X-DISCONTINUITY');
      lignes.push(`#EXTINF:${s.duree.toFixed(3)},`, `${base}/${dossier}/${s.fichier}`);
    }
    return lignes.join('\n') + '\n';
  }

  /** Un programme passé : tous les segments, une seule fois. */
  const playlistFinie = (base: string) =>
    ['#EXTM3U', '#EXT-X-VERSION:3', `#EXT-X-TARGETDURATION:${Math.ceil(Math.max(...segments.map((s) => s.duree)))}`, '#EXT-X-PLAYLIST-TYPE:VOD', ...segments.flatMap((s) => [`#EXTINF:${s.duree.toFixed(3)},`, `${base}/hls/${s.fichier}`]), '#EXT-X-ENDLIST'].join('\n') + '\n';

  const serveur = createServer((req, res) => {
    const u = new URL(req.url ?? '/', `http://${req.headers.host ?? 'localhost'}`);
    const base = u.origin;
    res.setHeader('access-control-allow-origin', '*');
    res.setHeader('access-control-allow-headers', '*');
    res.setHeader('access-control-expose-headers', '*');
    if (req.method === 'OPTIONS') return void res.writeHead(204).end();
    const image = (nom: string) => (nom ? `${base}/images/${nom}.webp` : '');
    const chemin = decodeURIComponent(u.pathname);
    if (!chemin.startsWith('/images/')) journal.push(chemin + u.search);
    if (bavard && /^\/(hls|h265)\/|\/secret\/\d+/.test(chemin)) noter(new Date().toISOString().slice(11, 23), req.method, chemin, req.headers.range);
    if (bavard && chemin === '/player_api.php') {
      const [recu, quoi] = [Date.now(), ['action', 'vod_id', 'series_id', 'stream_id'].map((c) => u.searchParams.get(c)).filter(Boolean).join(' ')];
      res.on('close', () => noter(new Date(recu).toISOString().slice(11, 23), quoi || 'compte', `${Date.now() - recu} ms`));
    }
    if ([...pannes].some((p) => chemin.includes(p) || u.search.includes(p))) return repondre(res, 500, 'panne', 'text/plain');

    if (chemin.startsWith('/images/')) return fichier(req, res, lire(join(IMAGES, chemin.slice(8).replace(/[^\w.-]/g, ''))), 'image/webp');
    if (chemin.startsWith('/hls/')) return fichier(req, res, lire(join(VIDEO, chemin.slice(5).replace(/[^\w.-]/g, ''))), chemin.endsWith('.ts') ? 'video/mp2t' : 'video/mp4');

    if (chemin.startsWith('/h265/')) {
      const ts = lire(join(VIDEO, chemin.slice(6).replace(/[^\w.-]/g, '')));
      return fichier(req, res, ts && enH265(ts), 'video/mp2t');
    }

    const flux = /^\/(?:(live|movie|series)\/)?([^/]+)\/([^/]+)\/(\d+)(?:\.(\w+))?$/.exec(chemin);
    if (flux) {
      const [, genre = 'live', utilisateur, mdp, id, ext] = flux;
      if (mdp !== 'secret' || utilisateur === 'expire') return repondre(res, 403, 'interdit', 'text/plain');
      if (genre === 'live' && ext === 'm3u8') {
        const donner = () => {
          listes.set(chemin, Date.now());
          repondre(res, 200, playlistDirect(base, f.direct.some((c) => String(c.id) === id && /HEVC/.test(c.nom)) ? 'h265' : 'hls'), 'application/vnd.apple.mpegurl');
        };
        // Le compte « lent » met sept secondes à ouvrir une chaîne ; une fois ouverte, il répond tout de suite.
        if (utilisateur === 'lent' && Date.now() - (listes.get(chemin) ?? 0) > 5000) return void setTimeout(donner, 7000);
        return donner();
      }
      if (genre === 'live') return directContinu(req, res);
      return ext === 'mkv' ? fichier(req, res, filmMkv(), 'video/x-matroska') : fichier(req, res, lire(join(VIDEO, 'film.mp4')), 'video/mp4');
    }

    if (/^\/timeshift\/demo\/secret\/\d+\/\d{4}-\d\d-\d\d:\d\d-\d\d\/\d+\.m3u8$/.test(chemin)) return repondre(res, 200, playlistFinie(base), 'application/vnd.apple.mpegurl');

    const utilisateur = u.searchParams.get('username') ?? '';
    const valide = u.searchParams.get('password') === 'secret' && ['demo', 'expire', 'sanshls', 'lent', 'bloque'].includes(utilisateur);
    if (utilisateur === 'bloque') return repondre(res, 403, '<html>Forbidden</html>', 'text/html');

    if (chemin === '/player_api.php') return api(res, u, base, valide, utilisateur, image);
    if (chemin === '/xmltv.php' || chemin === '/guide.xml' || chemin === '/guide.xml.gz') {
      if (chemin === '/xmltv.php' && !valide) return repondre(res, 403, 'interdit', 'text/plain');
      if (!guide || Date.now() - guide.ne > 3_000_000) guide = { ne: Date.now(), xml: xmltv() };
      if (!chemin.endsWith('.gz')) return repondre(res, 200, guide.xml, 'text/xml; charset=utf-8');
      return repondre(res, 200, (guide.gz ??= gzipSync(guide.xml)), 'application/gzip');
    }
    if (chemin === '/get.php' || chemin === '/liste.m3u') {
      if (chemin === '/get.php' && !valide) return repondre(res, 403, 'interdit', 'text/plain');
      return repondre(res, 200, m3u(base, image, chemin === '/liste.m3u' ? 'demo' : utilisateur), 'audio/x-mpegurl; charset=utf-8');
    }
    repondre(res, 404, '<html><body>404</body></html>', 'text/html');
  });

  function api(res: ServerResponse, u: URL, base: string, valide: boolean, utilisateur: string, image: (n: string) => string) {
    const envoyer = (x: unknown) => repondre(res, 200, JSON.stringify(x));
    if (!valide) return envoyer({ user_info: { auth: 0 } });
    const maintenant = Math.floor(Date.now() / 1000);
    const dans = (c: string) => !u.searchParams.has('category_id') || u.searchParams.get('category_id') === c;
    switch (u.searchParams.get('action')) {
      case null:
        return envoyer({
          user_info: { username: utilisateur, password: 'secret', message: '', auth: 1, status: utilisateur === 'expire' ? 'Expired' : 'Active', exp_date: utilisateur === 'expire' ? String(maintenant - 86400) : String(compte.fin), is_trial: '0', active_cons: '0', created_at: '1700000000', max_connections: '2', allowed_output_formats: utilisateur === 'sanshls' ? ['ts'] : ['m3u8', 'ts', 'rtmp'] },
          server_info: { url: u.hostname, port: u.port, https_port: '443', server_protocol: 'http', rtmp_port: '8880', timezone: 'Europe/Paris', timestamp_now: maintenant, time_now: texteDate(maintenant) },
        });
      case 'get_live_categories':
        return envoyer(f.categories.live);
      case 'get_vod_categories':
        return envoyer(f.categories.vod);
      case 'get_series_categories':
        return envoyer(f.categories.series);
      case 'get_live_streams':
        return envoyer(f.direct.filter((c) => dans(c.categorie)).map((c, i) => ({ num: i + 1, name: c.nom, stream_type: 'live', stream_id: c.id, stream_icon: image(c.logo), epg_channel_id: c.epg, added: '1700000000', is_adult: c.nom.startsWith('XXX') ? '1' : '0', category_id: c.categorie, category_ids: [Number(c.categorie)], custom_sid: '', tv_archive: c.rejeu ? 1 : 0, direct_source: '', tv_archive_duration: c.rejeu })));
      case 'get_vod_streams':
        return envoyer(f.films.filter((c) => dans(c.categorie)).map((v, i) => ({ num: i + 1, name: v.nom, stream_type: 'movie', stream_id: v.id, stream_icon: image(v.image), rating: v.note, rating_5based: Number(v.note || 0) / 2, added: String(v.ajout), is_adult: v.nom.startsWith('XXX') ? '1' : '0', category_id: v.categorie, container_extension: v.ext, custom_sid: null, direct_source: '' })));
      case 'get_series':
        return envoyer(
          f.series.filter((c) => dans(c.categorie)).map((v, i) => {
            const m = SERIES.find((s) => s.id === v.modele);
            return { num: i + 1, name: v.nom, series_id: v.id, cover: image(v.image), plot: m?.resume ?? '', cast: '', director: m?.realisation ?? '', genre: m?.genres.join(', ') ?? '', releaseDate: m ? `${m.annee}-01-15` : '', last_modified: String(v.ajout), rating: String(v.note), rating_5based: Number(v.note || 0) / 2, backdrop_path: m?.fond ? [image(m.fond)] : [], youtube_trailer: '', episode_run_time: '50', category_id: v.categorie };
          }),
        );
      case 'get_vod_info': {
        const v = f.films.find((x) => String(x.id) === u.searchParams.get('vod_id'));
        const m = FILMS.find((x) => x.id === v?.modele);
        // Comme chez les vrais fournisseurs : sans fiche, « info » est un tableau vide.
        if (!v || !m) return envoyer({ info: [], movie_data: { stream_id: v?.id, name: v?.nom, container_extension: v?.ext } });
        return envoyer({ info: { movie_image: image(m.affiche ?? ''), tmdb_id: '', name: m.titre, plot: m.resume, cast: m.avec, director: m.realisation, genre: m.genres.join(' / '), releasedate: `${m.annee}-02-11`, rating: m.note, duration_secs: m.duree * 60, duration: `${deux(Math.floor(m.duree / 60))}:${deux(m.duree % 60)}:00`, backdrop_path: m.fond ? [image(m.fond)] : [], youtube_trailer: m.id === 'desert' ? 'aqz-KE-bpKQ' : '', video: [], audio: [], bitrate: 0 }, movie_data: { stream_id: v.id, name: v.nom, added: String(v.ajout), category_id: v.categorie, container_extension: v.ext } });
      }
      case 'get_series_info': {
        const v = f.series.find((x) => String(x.id) === u.searchParams.get('series_id'));
        if (!v) return envoyer([]);
        const m = SERIES.find((s) => s.id === v.modele);
        const episodes: Record<string, unknown[]> = {};
        for (const e of episodesDe(v)) (episodes[String(e.saison)] ??= []).push({ id: e.id, episode_num: e.numero, title: e.titre, container_extension: v.ext, info: { movie_image: image(e.image), plot: e.resume, duration_secs: e.duree * 60, duration: `00:${deux(Math.min(59, e.duree))}:00`, releasedate: '' }, custom_sid: '', added: String(v.ajout), season: e.saison, direct_source: '' });
        return envoyer({ seasons: Object.keys(episodes).map((s) => ({ season_number: Number(s), name: `Saison ${s}`, episode_count: 8, cover: '', overview: '' })), info: { name: v.nom, cover: image(v.image), plot: m?.resume ?? '', cast: '', director: m?.realisation ?? '', genre: m?.genres.join(', ') ?? '', releaseDate: '', rating: String(v.note), backdrop_path: m?.fond ? [image(m.fond)] : [], youtube_trailer: '' }, episodes });
      }
      case 'get_short_epg':
      case 'get_simple_data_table': {
        const c = f.direct.find((x) => String(x.id) === u.searchParams.get('stream_id'))?.chaine;
        const court = u.searchParams.get('action') === 'get_short_epg';
        let liste: Passage[] = c ? programmesDe(c, maintenant) : [];
        if (court) liste = liste.filter((p) => p.fin > maintenant).slice(0, Number(u.searchParams.get('limit') ?? 4));
        return envoyer({ epg_listings: liste.map((p, i) => ({ id: String(i), epg_id: '1', title: b64(p.titre), lang: 'fr', start: texteDate(p.debut), end: texteDate(p.fin), description: b64(p.resume), channel_id: `${c?.id}.fr`, start_timestamp: String(p.debut), stop_timestamp: String(p.fin), ...(court ? {} : { now_playing: 0, has_archive: p.fin < maintenant ? 1 : 0 }) })) });
      }
      default:
        return envoyer([]);
    }
  }

  // Long à écrire, et rien d’autre ne répond pendant ce temps : il est gardé cinquante minutes.
  let guide: { ne: number; xml: string; gz?: Buffer } | undefined;
  const xml = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;');
  function xmltv(): string {
    const maintenant = Math.floor(Date.now() / 1000);
    const chaines = [...new Map(f.direct.filter((d) => d.chaine).map((d) => [d.epg, d])).values()];
    const quand = (s: number) => `${new Date(s * 1000).toISOString().replace(/[-:T]/g, '').slice(0, 14)} +0000`;
    return `<?xml version="1.0" encoding="utf-8" ?>\n<!DOCTYPE tv SYSTEM "xmltv.dtd">\n<tv generator-info-name="faux serveur">\n${chaines.map((d) => `<channel id="${d.epg}"><display-name>${xml(d.chaine?.nom ?? '')}</display-name></channel>`).join('\n')}\n${chaines.flatMap((d) => (d.chaine ? programmesDe(d.chaine, maintenant).map((p) => `<programme start="${quand(p.debut)}" stop="${quand(p.fin)}" channel="${d.epg}"><title lang="fr">${xml(p.titre)}</title><desc lang="fr"><![CDATA[${p.resume}]]></desc></programme>`) : [])).join('\n')}\n</tv>\n`;
  }

  function m3u(base: string, image: (n: string) => string, utilisateur: string): string {
    const nom = (id: string, c: Record<string, { category_id: string; category_name: string }[]>) => Object.values(c).flat().find((x) => x.category_id === id)?.category_name ?? '';
    const l = [`#EXTM3U url-tvg="${base}/guide.xml.gz"`];
    const ligne = (a: { epg?: string | null; nom: string; image: string; groupe: string }, adresse: string) => l.push(`#EXTINF:-1 tvg-id="${a.epg ?? ''}" tvg-name="${a.nom}" tvg-logo="${image(a.image)}" group-title="${a.groupe}",${a.nom}`, adresse);
    for (const d of f.direct) ligne({ epg: d.epg, nom: d.nom, image: d.logo, groupe: nom(d.categorie, f.categories) }, `${base}/${utilisateur}/secret/${d.id}`);
    for (const v of f.films) ligne({ nom: v.nom, image: v.image, groupe: nom(v.categorie, f.categories) }, `${base}/movie/${utilisateur}/secret/${v.id}.${v.ext}`);
    for (const s of f.series) for (const e of episodesDe(s)) ligne({ nom: e.titre.replace(/ - (S\d+E\d+)/, ' $1'), image: s.image, groupe: nom(s.categorie, f.categories) }, `${base}/series/${utilisateur}/secret/${e.id}.${s.ext}`);
    return l.join('\n') + '\n';
  }

  // Devant l’appli, tout est lu et le film fabriqué d’avance : sur une machine chargée, s’y prendre à la demande le faisait attendre plus de dix secondes.
  if (bavard) {
    for (const d of [IMAGES, VIDEO]) for (const nom of existsSync(d) ? readdirSync(d) : []) lire(join(d, nom));
    filmMkv();
  }
  await new Promise<void>((ok) => serveur.listen(port, hote, ok));
  const adresse = serveur.address();
  const reel = typeof adresse === 'object' && adresse ? adresse.port : port;
  return { url: `http://127.0.0.1:${reel}`, port: reel, journal, pannes, compte, fournisseur: f, arreter: () => new Promise<void>((ok) => (serveur.closeAllConnections(), serveur.close(() => ok()))) };
}

if (process.argv[1] && import.meta.filename === process.argv[1]) {
  const s = await demarrer({ port: Number(process.argv[2] ?? 8090), hote: '0.0.0.0', volume: Number(process.argv[3] ?? 6000), monde: process.argv[4] === 'monde', bavard: true });
  console.log(`Faux serveur prêt sur ${s.url}, compte demo / secret`);
}
