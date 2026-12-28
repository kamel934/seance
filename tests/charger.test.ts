import * as fc from 'fast-check';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { chargerGuide, chargerSource, verifier } from '@/domaine/charger';
import { Decodeur } from '@/domaine/reseau';
import type { Source } from '@/domaine/source';
import { demarrer } from '../faux-serveur/serveur';

let serveur: Awaited<ReturnType<typeof demarrer>>;
beforeAll(async () => void (serveur = await demarrer({ volume: 60 })));
afterAll(() => serveur.arreter());
beforeEach(() => {
  serveur.pannes.clear();
  serveur.journal.length = 0;
});

const source = (acces: Source['acces']): Source => ({ id: 's', nom: 'Maison', acces });

describe('Ajouter une source', () => {
  it('un lien M3U de fournisseur passe par Xtream, plus rapide et plus complet', async () => {
    const lien = `${serveur.url}/get.php?username=demo&password=secret&type=m3u_plus&output=ts`;
    expect(await verifier({ genre: 'm3u', lien })).toMatchObject({ acces: { genre: 'xtream', serveur: serveur.url, utilisateur: 'demo', motDePasse: 'secret' }, connexions: 2, hls: true });
  });

  it('garde le lien M3U si le serveur n’ouvre pas son accès Xtream', async () => {
    serveur.pannes.add('player_api');
    const lien = `${serveur.url}/get.php?username=demo&password=secret&type=m3u_plus&output=ts`;
    expect(await verifier({ genre: 'm3u', lien })).toEqual({ acces: { genre: 'm3u', lien } });
  });

  it('refuse une page web donnée à la place d’une liste', async () => {
    await expect(verifier({ genre: 'm3u', lien: `${serveur.url}/rien` })).rejects.toMatchObject({ code: 'illisible' });
    await expect(verifier({ genre: 'm3u', lien: `${serveur.url}/images/a-desert.webp` })).rejects.toMatchObject({ code: 'illisible' });
  });
});

describe('Charger une source', () => {
  it('donne le même catalogue par Xtream et par M3U', async () => {
    const x = await chargerSource(source({ genre: 'xtream', serveur: serveur.url, utilisateur: 'demo', motDePasse: 'secret' }));
    const m = await chargerSource(source({ genre: 'm3u', lien: `${serveur.url}/liste.m3u` }));
    const resume = (c: typeof x) => [c.chaines.map((y) => [y.id, y.versions.length]), c.films.map((y) => y.id).sort(), c.series.map((y) => y.id).sort(), c.categories.map((k) => [k.id, k.nombre]).sort()];
    expect(resume(m)).toEqual(resume(x));
    expect(m.guides).toEqual([`${serveur.url}/guide.xml.gz`]);
  });

  it('lit une liste copiée dans l’appli', async () => {
    const c = await chargerSource(source({ genre: 'fichier', chemin: 'x', nomFichier: 'salon.m3u' }), { lireFichier: () => Promise.resolve('#EXTINF:-1,Une\nhttp://flux.test/1.m3u8') });
    expect(c.chaines.map((y) => y.nom)).toEqual(['Une']);
  });

  it('prévient quand la liste est vide', async () => {
    await expect(chargerSource(source({ genre: 'fichier', chemin: 'x', nomFichier: 'vide.m3u' }), { lireFichier: () => Promise.resolve('#EXTM3U\n') })).rejects.toMatchObject({ code: 'vide' });
  });

  it('annonce son avancement', async () => {
    const etapes = new Set<string>();
    await chargerSource(source({ genre: 'xtream', serveur: serveur.url, utilisateur: 'demo', motDePasse: 'secret' }), { avancer: (a) => etapes.add(a.etape) });
    expect([...etapes]).toEqual(['chaines', 'films', 'series', 'rangement']);
  });
});

describe('Charger le guide TV', () => {
  it.each(['guide.xml.gz', 'guide.xml'])('%s', async (fichier) => {
    const maintenant = Date.now();
    const g = await chargerGuide([`${serveur.url}/${fichier}`], [{ id: 'FR:une', epg: 'une.fr', nom: 'Une' }], { de: maintenant - 3_600_000, a: maintenant + 6 * 3_600_000 });
    const enCours = g['FR:une']?.find((p) => p.debut <= maintenant && p.fin > maintenant);
    expect(enCours?.titre).toBeTruthy();
    expect(Object.keys(g)).toEqual(['FR:une']);
  });

  it('continue avec le guide suivant si le premier est en panne', async () => {
    const maintenant = Date.now();
    const g = await chargerGuide([`${serveur.url}/absent.xml`, `${serveur.url}/guide.xml`], [{ id: 'a', epg: 'une.fr', nom: 'Une' }], { de: maintenant, a: maintenant + 3_600_000 });
    expect(g['a']?.length).toBeGreaterThan(0);
  });
});

describe('Décoder un texte reçu par morceaux', () => {
  it('ne coupe jamais une lettre accentuée ni un pictogramme', async () => {
    await fc.assert(
      fc.property(fc.string({ unit: 'grapheme', maxLength: 60 }), fc.integer({ min: 1, max: 7 }), (texte, pas) => {
        const octets = new TextEncoder().encode(texte);
        const d = new Decodeur();
        let lu = '';
        for (let i = 0; i < octets.length; i += pas) lu += d.decoder(octets.slice(i, i + pas));
        expect(lu + d.fin()).toBe(texte);
      }),
    );
  });

  it('comprend aussi les vieilles listes en Latin-1', () => {
    const d = new Decodeur();
    expect(d.decoder(Uint8Array.from([0x54, 0xe9, 0x6c, 0xe9, 0x20, 0x31])) + d.fin()).toBe('Télé 1');
  });
});
