import { createServer, type Server, type ServerResponse } from 'node:http';
import type { AddressInfo } from 'node:net';
import { afterEach, describe, expect, it } from 'vitest';
import { chargerSource, verifier } from '@/domaine/charger';
import { demanderJson } from '@/domaine/reseau';
import { connecter, guideCourt } from '@/domaine/xtream';

let serveur: Server | undefined;
let coupees = 0;
afterEach(() => {
  serveur?.closeAllConnections();
  serveur?.close();
});
/** Un serveur qui répond ce qu’on lui dit, au rythme qu’on veut. */
async function servir(repondre: (res: ServerResponse) => void | Promise<void>): Promise<string> {
  coupees = 0;
  serveur = createServer((_, res) => {
    res.on('close', () => void (res.writableFinished || coupees++));
    res.writeHead(200);
    void repondre(res);
  });
  await new Promise<void>((ok) => serveur?.listen(0, '127.0.0.1', ok));
  return `http://127.0.0.1:${(serveur.address() as AddressInfo).port}`;
}
const attendre = (ms: number) => new Promise((ok) => setTimeout(ok, ms));
const m3u = (lien: string) => ({ id: 's', nom: 'Maison', acces: { genre: 'm3u' as const, lien } });

describe('Un téléchargement qui se passe mal', () => {
  it('abandonne quand le serveur se tait au milieu de sa réponse', async () => {
    const url = await servir((res) => void res.write('[1, 2,'));
    await expect(demanderJson(url, { silence: 150 })).rejects.toMatchObject({ code: 'injoignable' });
  }, 3_000);

  it('laisse finir un serveur lent mais vivant', async () => {
    const url = await servir(async (res) => {
      for (const c of '[1,2,3]') {
        res.write(c);
        await attendre(60);
      }
      res.end();
    });
    expect(await demanderJson(url, { silence: 200, delai: 200 })).toEqual([1, 2, 3]);
  });

  it('s’arrête dès qu’on l’annule, même au milieu', async () => {
    const url = await servir((res) => void res.write('[1, 2,'));
    const arret = new AbortController();
    setTimeout(() => arret.abort(), 100);
    await expect(demanderJson(url, { signal: arret.signal })).rejects.toBeDefined();
    await attendre(50);
    expect(coupees).toBe(1);
  }, 3_000);

  it('ne télécharge pas toute une liste pour la reconnaître', async () => {
    let envoyes = 0;
    const url = await servir(async (res) => {
      res.write('#EXTM3U\n');
      while (!res.destroyed && envoyes < 200) {
        res.write('#EXTINF:-1,Une\nhttp://flux.test/1.m3u8\n'.repeat(20));
        envoyes++;
        await attendre(5);
      }
      res.end();
    });
    await verifier({ genre: 'm3u', lien: url });
    await attendre(60);
    expect(envoyes).toBeLessThan(100);
    expect(coupees).toBe(1);
  });
});

describe('Une liste M3U reçue par petits morceaux', () => {
  it('se lit même si le premier paquet s’arrête après deux lettres', async () => {
    const url = await servir(async (res) => {
      res.write('#E');
      await attendre(40);
      res.end('XTM3U\n#EXTINF:-1,Une\nhttp://flux.test/1.m3u8\n');
    });
    expect((await chargerSource(m3u(url))).chaines.map((c) => c.nom)).toEqual(['Une']);
  });

  it('une page web reste refusée, même très courte', async () => {
    const url = await servir((res) => void res.end('<html>'));
    await expect(chargerSource(m3u(url))).rejects.toMatchObject({ code: 'illisible' });
  });
});

describe('Les titres du guide', () => {
  const b64 = (o: Buffer) => o.toString('base64');
  it.each([
    ['encodé', b64(Buffer.from('Journal de la nuit')), 'Journal de la nuit'],
    ['encodé, avec des accents', b64(Buffer.from('L’été')), 'L’été'],
    ['encodé en Latin-1', b64(Buffer.from('Météo de la soirée', 'latin1')), 'Météo de la soirée'],
    ['écrit en clair', 'News', 'News'],
    ['écrit en clair, sur deux mots', 'Le Journal', 'Le Journal'],
    ['écrit en clair, d’un seul mot court', 'Film', 'Film'],
  ])('%s', async (_, title, attendu) => {
    const url = await servir((res) => void res.end(JSON.stringify({ epg_listings: [{ title, start_timestamp: '100', stop_timestamp: '200' }] })));
    const programmes = await guideCourt({ genre: 'xtream', serveur: url, utilisateur: 'a', motDePasse: 'b' }, '1');
    expect(programmes.map((p) => p.titre)).toEqual([attendu]);
  });

  it('un compte illisible reste expliqué', async () => {
    const url = await servir((res) => void res.end('bonjour'));
    await expect(connecter({ genre: 'xtream', serveur: url, utilisateur: 'a', motDePasse: 'b' })).rejects.toMatchObject({ code: 'illisible' });
  });
});
