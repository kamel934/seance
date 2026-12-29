/**
 * Un vrai MKV fabriqué à partir du film de démonstration : les mêmes images, le son en deux langues et deux sous-titres.
 * C’est la forme de la plupart des films chez les fournisseurs, et l’iPhone ne sait pas la lire sans VLC.
 */

// ── Lire le MP4 ──

/** Contenu de la boîte qui porte ce nom, en suivant le chemin donné. */
function boites(d: Buffer, chemin: string): Buffer[] {
  const [nom, ...suite] = chemin.split('/');
  const trouvees: Buffer[] = [];
  for (let p = 0; p + 8 <= d.length; ) {
    const taille = d.readUInt32BE(p) || d.length - p;
    if (d.toString('latin1', p + 4, p + 8) === nom) trouvees.push(d.subarray(p + 8, p + taille));
    p += taille;
  }
  return suite.length ? trouvees.flatMap((b) => boites(b, suite.join('/'))) : trouvees;
}
const nombres = (b: Buffer, debut: number) => Array.from({ length: Math.floor((b.length - debut) / 4) }, (_, i) => b.readUInt32BE(debut + i * 4));

interface Morceau {
  ms: number;
  cle: boolean;
  octets: Buffer;
}

/** Les images ou le son d’une piste, dans l’ordre. */
function morceaux(film: Buffer, trak: Buffer): Morceau[] {
  const table = (nom: string) => boites(trak, `mdia/minf/stbl/${nom}`)[0];
  const echelle = boites(trak, 'mdia/mdhd')[0]!.readUInt32BE(12);
  const [, , ...durees] = nombres(table('stts')!, 0);
  const [, , ...groupes] = nombres(table('stsc')!, 0);
  const [, , , ...tailles] = nombres(table('stsz')!, 0);
  const [, , ...positions] = nombres(table('stco')!, 0);
  const cles = table('stss');
  const images = cles && new Set(nombres(cles, 8));
  const l: Morceau[] = [];
  let n = 0;
  positions.forEach((position, bloc) => {
    let g = 0;
    while (g + 3 < groupes.length && groupes[g + 3]! <= bloc + 1) g += 3;
    for (let k = 0; k < groupes[g + 1]!; k++, n++) {
      const taille = tailles[n]!;
      // Toutes les images et tous les sons de ce film durent autant.
      l.push({ ms: Math.round((n * durees[1]! * 1000) / echelle), cle: !images || images.has(n + 1), octets: film.subarray(position, position + taille) });
      position += taille;
    }
  });
  return l;
}

// ── Écrire le Matroska ──

const entier = (n: number) => {
  const o: number[] = [];
  do o.unshift(n % 256);
  while ((n = Math.floor(n / 256)) > 0);
  return Buffer.from(o);
};
const large = (n: number) => {
  const b = Buffer.alloc(8);
  b.writeBigUInt64BE(BigInt(n));
  return b;
};
const reel = (n: number) => {
  const b = Buffer.alloc(8);
  b.writeDoubleBE(n);
  return b;
};
const texte = (t: string) => Buffer.from(t, 'utf8');
/** Un élément : son nom, sa taille sur huit octets, son contenu. */
function el(id: number, ...contenu: Buffer[]) {
  const c = Buffer.concat(contenu);
  const taille = large(c.length);
  taille[0] = 1;
  return Buffer.concat([entier(id), taille, c]);
}

const PAROLES: Record<string, string[]> = {
  fre: ['Tu entends la mer ?', 'Pas encore. Attends que le vent tourne.', 'Le phare s’est éteint hier soir.', 'Alors on part maintenant.'],
  eng: ['Can you hear the sea?', 'Not yet. Wait for the wind to turn.', 'The lighthouse went dark last night.', 'Then we leave now.'],
};

export function fabriquerMkv(film: Buffer): Buffer {
  const pistes = boites(film, 'moov/trak');
  const image = pistes[0]!, son = pistes[1]!;
  const description = (trak: Buffer) => boites(trak, 'mdia/minf/stbl/stsd')[0]!.subarray(16);
  const avc = description(image), aac = description(son);
  const reglageImage = boites(avc.subarray(78), 'avcC')[0]!;
  // Le réglage du son se trouve derrière l’étiquette 5, après une taille d’un à quatre octets.
  const esds = boites(aac.subarray(28), 'esds')[0]!;
  let p = 4;
  const etiquette = () => {
    const nom = esds[p++]!;
    let taille = 0, o: number;
    do {
      o = esds[p++]!;
      taille = taille * 128 + (o & 127);
    } while (o & 128);
    return { nom, taille };
  };
  let e = etiquette();
  while (e.nom !== 5) {
    p += e.nom === 3 ? 3 : e.nom === 4 ? 13 : e.taille;
    e = etiquette();
  }
  const reglageSon = esds.subarray(p, p + e.taille);

  const images = morceaux(film, image), sons = morceaux(film, son);
  const duree = sons.at(-1)!.ms;

  /** Durée d’une image ou d’un bout de son. Sans elle, VLC croit à une coupure entre deux images complètes et lit tout le film d’un trait. */
  const pas = (trak: Buffer) => {
    const echelle = boites(trak, 'mdia/mdhd')[0]!.readUInt32BE(12), duree = boites(trak, 'mdia/minf/stbl/stts')[0]!.readUInt32BE(12);
    return el(0x23e383, entier(Math.round((duree * 1e9) / echelle)));
  };
  const piste = (n: number, type: number, codec: string, langue: string, nom: string, defaut: boolean, ...plus: Buffer[]) =>
    el(0xae, el(0xd7, entier(n)), el(0x73c5, entier(n)), el(0x83, entier(type)), el(0x88, entier(defaut ? 1 : 0)), el(0x9c, entier(0)), el(0x22b59c, texte(langue)), ...(nom ? [el(0x536e, texte(nom))] : []), el(0x86, texte(codec)), ...plus);
  const voix = [pas(son), el(0x63a2, reglageSon), el(0xe1, el(0xb5, reel(44100)), el(0x9f, entier(aac.readUInt16BE(16))))];
  const tracks = el(
    0x1654ae6b,
    piste(1, 1, 'V_MPEG4/ISO/AVC', 'und', '', true, pas(image), el(0x63a2, reglageImage), el(0xe0, el(0xb0, entier(avc.readUInt16BE(24))), el(0xba, entier(avc.readUInt16BE(26))))),
    piste(2, 2, 'A_AAC', 'fre', '', true, ...voix),
    piste(3, 2, 'A_AAC', 'eng', '', false, ...voix),
    piste(4, 17, 'S_TEXT/UTF8', 'fre', '', false),
    piste(5, 17, 'S_TEXT/UTF8', 'eng', '', false),
  );
  const info = el(0x1549a966, el(0x2ad7b1, entier(1_000_000)), el(0x4489, reel(duree)), el(0x4d80, texte('faux-serveur')), el(0x5741, texte('faux-serveur')));

  // Un groupe par image complète : c’est là que l’on peut sauter.
  const departs = images.filter((m) => m.cle).map((m) => m.ms);
  const bloc = (n: number, ms: number, cle: boolean, octets: Buffer) => {
    const tete = Buffer.alloc(4);
    tete[0] = 0x80 | n;
    tete.writeInt16BE(ms, 1);
    tete[3] = cle ? 0x80 : 0;
    return Buffer.concat([tete, octets]);
  };
  const groupes = departs.map((debut, i) => {
    const fin = departs[i + 1] ?? Infinity;
    const dedans = (m: { ms: number }) => m.ms >= debut && m.ms < fin;
    const l = [
      ...images.filter(dedans).map((m) => ({ ms: m.ms, b: el(0xa3, bloc(1, m.ms - debut, m.cle, m.octets)) })),
      ...sons.filter(dedans).flatMap((m) => [2, 3].map((n) => ({ ms: m.ms, b: el(0xa3, bloc(n, m.ms - debut, true, m.octets)) }))),
      ...Object.values(PAROLES).flatMap((phrases, k) =>
        Array.from({ length: Math.floor(duree / 4000) }, (_, j) => ({ ms: j * 4000 + 500, t: phrases[j % phrases.length]! }))
          .filter(dedans)
          .map((m) => ({ ms: m.ms, b: el(0xa0, el(0xa1, bloc(4 + k, m.ms - debut, false, texte(m.t))), el(0x9b, entier(3200))) })),
      ),
    ].sort((a, b) => a.ms - b.ms);
    return el(0x1f43b675, el(0xe7, entier(debut)), ...l.map((x) => x.b));
  });

  // Le sommaire précède les images : sa taille ne dépend pas des positions qu’il donne.
  const sommaire = (avant: number) => {
    let position = avant;
    return el(
      0x1c53bb6b,
      ...groupes.map((g, i) => {
        const c = el(0xbb, el(0xb3, entier(departs[i]!)), el(0xb7, el(0xf7, entier(1)), el(0xf1, large(position))));
        position += g.length;
        return c;
      }),
    );
  };
  const avant = info.length + tracks.length + sommaire(0).length;
  const entete = el(0x1a45dfa3, el(0x4286, entier(1)), el(0x42f7, entier(1)), el(0x42f2, entier(4)), el(0x42f3, entier(8)), el(0x4282, texte('matroska')), el(0x4287, entier(4)), el(0x4285, entier(2)));
  return Buffer.concat([entete, el(0x18538067, info, tracks, sommaire(avant), ...groupes)]);
}
