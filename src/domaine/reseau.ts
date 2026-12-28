/** Téléchargements : délais, et erreurs que l’on peut expliquer à l’écran. */

export type CodeErreur = 'identifiants' | 'expire' | 'refuse' | 'injoignable' | 'illisible' | 'vide';

const EXPLICATIONS: Record<CodeErreur, string> = {
  identifiants: 'Le serveur ne reconnaît pas ce nom d’utilisateur ou ce mot de passe. Vérifie les majuscules.',
  expire: 'Cet abonnement est terminé. Demande un renouvellement à ton fournisseur.',
  refuse: 'Le serveur refuse l’accès. Il bloque peut-être ta connexion : essaie en 5G ou sans VPN.',
  injoignable: 'Le serveur ne répond pas. Vérifie l’adresse et ta connexion.',
  illisible: 'Cette adresse répond, mais pas comme un serveur IPTV. Vérifie-la, port compris.',
  vide: 'Aucune chaîne, aucun film ni aucune série dans cette source.',
};

export class ErreurSource extends Error {
  override name = 'ErreurSource';
  constructor(readonly code: CodeErreur) {
    super(EXPLICATIONS[code]);
  }
}

export interface Options {
  signal?: AbortSignal;
  /** Temps laissé au serveur pour commencer à répondre, en millisecondes. */
  delai?: number;
  /** Silence toléré au milieu d’une réponse, en millisecondes. */
  silence?: number;
  entetes?: Record<string, string>;
}

type Recevoir = (octets: Uint8Array) => void | Promise<void>;

/**
 * Télécharge une adresse morceau par morceau, sans jamais garder le fichier entier en mémoire.
 * Le délai et l’annulation valent jusqu’au dernier octet. Toute panne du réseau devient une ErreurSource ;
 * ce que lève `recevoir` arrête le téléchargement et ressort tel quel.
 */
export async function telecharger(adresse: string, { signal, delai = 20_000, silence = 45_000, entetes }: Options, recevoir: Recevoir): Promise<void> {
  const arret = new AbortController();
  const annuler = () => arret.abort();
  if (signal?.aborted) annuler();
  signal?.addEventListener('abort', annuler);
  /** Attend le serveur, mais pas plus de `ms`. Toutes les plateformes n’interrompent pas une lecture d’elles-mêmes. */
  const attendre = async <T>(promesse: Promise<T>, ms: number): Promise<T> => {
    let minuterie: ReturnType<typeof setTimeout> | undefined;
    let rompre: () => void = () => undefined;
    const rupture = new Promise<never>((_, non) => {
      rompre = () => non(new ErreurSource('injoignable'));
      minuterie = setTimeout(rompre, ms);
      if (arret.signal.aborted) rompre();
      else arret.signal.addEventListener('abort', rompre);
    });
    try {
      return await Promise.race([promesse, rupture]);
    } catch (e) {
      throw e instanceof ErreurSource || signal?.aborted ? e : new ErreurSource('injoignable');
    } finally {
      clearTimeout(minuterie);
      arret.signal.removeEventListener('abort', rompre);
    }
  };

  let fini = false;
  try {
    const reponse = await attendre(fetch(adresse, { signal: arret.signal, headers: entetes }), delai);
    if (reponse.status === 401 || reponse.status === 403) throw new ErreurSource('refuse');
    if (reponse.status === 404) throw new ErreurSource('illisible');
    if (!reponse.ok) throw new ErreurSource('injoignable');
    const lecteur = reponse.body?.getReader();
    if (!lecteur) await recevoir(new Uint8Array(await attendre(reponse.arrayBuffer(), Math.max(delai, silence))));
    else
      for (;;) {
        const { done, value } = await attendre(lecteur.read(), silence);
        if (done) break;
        await recevoir(value);
      }
    fini = true;
  } finally {
    signal?.removeEventListener('abort', annuler);
    if (!fini) annuler();
  }
}

export async function demanderJson(adresse: string, options: Options = {}): Promise<unknown> {
  const decodeur = new Decodeur();
  let texte = '';
  await telecharger(adresse, options, (octets) => void (texte += decodeur.decoder(octets)));
  texte += decodeur.fin();
  try {
    return JSON.parse(texte.replace(/^\ufeff/, '')) as unknown;
  } catch {
    throw new ErreurSource('illisible');
  }
}

/** Assemble les octets reçus en texte UTF-8, sans couper une lettre entre deux morceaux ; à défaut, Latin-1. */
export class Decodeur {
  private readonly utf8 = new TextDecoder('utf-8', { fatal: true });
  private reste = new Uint8Array(0);
  private latin = false;

  decoder(octets: Uint8Array): string {
    let tout = octets;
    if (this.reste.length) {
      tout = new Uint8Array(this.reste.length + octets.length);
      tout.set(this.reste);
      tout.set(octets, this.reste.length);
    }
    const fin = this.latin ? tout.length : coupure(tout);
    this.reste = tout.slice(fin);
    return this.lire(tout.subarray(0, fin));
  }

  fin(): string {
    const s = this.lire(this.reste);
    this.reste = new Uint8Array(0);
    return s;
  }

  private lire(octets: Uint8Array): string {
    if (!octets.length) return '';
    if (!this.latin) {
      try {
        return this.utf8.decode(octets);
      } catch {
        this.latin = true;
      }
    }
    let s = '';
    for (let i = 0; i < octets.length; i += 4096) s += String.fromCharCode(...octets.subarray(i, i + 4096));
    return s;
  }
}

/** Où couper pour ne pas séparer les octets d’un même caractère. */
function coupure(o: Uint8Array): number {
  for (let i = o.length - 1; i >= 0 && i >= o.length - 4; i--) {
    const b = o[i] ?? 0;
    if (b < 0x80) return o.length;
    if (b >= 0xc0) return i + (b >= 0xf0 ? 4 : b >= 0xe0 ? 3 : 2) > o.length ? i : o.length;
  }
  return o.length;
}
