/** Sert l’appli exportée pour le navigateur : toute adresse inconnue rend la page d’accueil, comme le ferait l’appli. */
import { createReadStream, existsSync, statSync } from 'node:fs';
import { createServer } from 'node:http';
import { extname, join, normalize } from 'node:path';

const DOSSIER = join(import.meta.dirname, '..', 'dist');
const TYPES: Record<string, string> = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css', '.json': 'application/json', '.ttf': 'font/ttf', '.png': 'image/png', '.ico': 'image/x-icon' };

createServer((req, res) => {
  const chemin = normalize(decodeURIComponent(new URL(req.url ?? '/', 'http://x').pathname));
  const voulu = join(DOSSIER, chemin);
  const fichier = voulu.startsWith(DOSSIER) && existsSync(voulu) && statSync(voulu).isFile() ? voulu : join(DOSSIER, 'index.html');
  res.writeHead(200, { 'content-type': TYPES[extname(fichier)] ?? 'application/octet-stream', 'cache-control': 'no-store' });
  createReadStream(fichier).pipe(res);
}).listen(Number(process.argv[2] ?? 8470), '127.0.0.1', () => console.log('appli prête'));
