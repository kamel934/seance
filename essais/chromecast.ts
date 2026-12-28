/** Un faux Chromecast, posé dans la page avant que l’appli ne démarre. Il répond comme un vrai, avec les mêmes délais. */
import type { Page } from '@playwright/test';
import type { SignalTele, VideoTele } from '../src/domaine/tele.ts';

export interface OptionsChromecast {
  /** Fins d’adresse que cette télé ne sait pas lire. */
  refuse?: string[];
  duree?: number;
}

export async function poserChromecast(page: Page, options: OptionsChromecast = {}) {
  await page.addInitScript(({ refuse = [], duree = 5400 }: OptionsChromecast) => {
    const appareils = [{ id: 'salon', nom: 'Salon' }, { id: 'chambre', nom: 'Chambre' }];
    const journal: string[] = [];
    let signaler: (s: SignalTele) => void = () => undefined;
    let video: VideoTele | undefined;
    let position = 0;
    let joue = false;
    const plusTard = (ms: number, f: () => void) => void setTimeout(f, ms);
    setInterval(() => {
      if (!video || !joue) return;
      position += 1;
      signaler({ type: 'temps', position, duree: video.direct ? 0 : duree });
    }, 1000);
    const google = {
      journal,
      chercher(voir: (l: typeof appareils) => void) {
        plusTard(500, () => voir(appareils));
        return () => undefined;
      },
      ecouter(f: typeof signaler) {
        signaler = f;
      },
      async connecter(id: string) {
        journal.push(`connecter ${id}`);
        const appareil = appareils.find((a) => a.id === id);
        if (!appareil) throw new Error('inconnu');
        plusTard(400, () => signaler({ type: 'connecte', appareil, volume: 0.35 }));
      },
      async quitter() {
        journal.push('quitter');
        video = undefined;
        joue = false;
        plusTard(100, () => signaler({ type: 'deconnecte' }));
      },
      async charger(v: VideoTele) {
        journal.push(`charger ${v.cle} ${v.adresse} à ${Math.round(v.depart)}`);
        if (refuse.some((fin) => v.adresse.endsWith(fin))) throw new Error('format refusé');
        video = v;
        position = v.depart;
        plusTard(500, () => {
          joue = true;
          signaler({ type: 'etat', etat: 'joue' });
        });
      },
      async lire() {
        joue = true;
        plusTard(80, () => signaler({ type: 'etat', etat: 'joue' }));
      },
      async pause() {
        joue = false;
        plusTard(80, () => signaler({ type: 'etat', etat: 'pause' }));
      },
      async aller(t: number) {
        journal.push(`aller ${Math.round(t)}`);
        position = t;
      },
      async volume(v: number) {
        journal.push(`volume ${v.toFixed(2)}`);
      },
      async vitesse(v: number) {
        journal.push(`vitesse ${v}`);
      },
      async pistes(cles: string[]) {
        journal.push(`pistes ${cles.join('+')}`);
      },
      /** Va presque à la fin, puis termine la vidéo. */
      finir() {
        position = duree;
        signaler({ type: 'temps', position, duree });
        joue = false;
        signaler({ type: 'fin' });
      },
      /** Quelqu’un éteint la télé. */
      eteindre() {
        video = undefined;
        joue = false;
        signaler({ type: 'deconnecte' });
      },
    };
    (globalThis as { chromecastDEssai?: unknown }).chromecastDEssai = google;
  }, options);
}

type FausseTele = { journal: string[]; finir: () => void; eteindre: () => void };
const laTele = 'chromecastDEssai';
export const telecommandeDEssai = (page: Page, ordre: 'finir' | 'eteindre') => page.evaluate(([nom, o]) => (globalThis as unknown as Record<string, FausseTele>)[nom ?? '']?.[o as 'finir'](), [laTele, ordre]);
export const journalTele = (page: Page) => page.evaluate(() => (globalThis as unknown as { chromecastDEssai: { journal: string[] } }).chromecastDEssai.journal);
