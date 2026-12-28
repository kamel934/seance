/** Ce qui passe ce soir sur les chaînes de l’utilisateur, et les matchs du jour. */
import { useMemo } from 'react';
import type { Catalogue, Chaine } from '@/domaine/catalogue';
import { ceSoir, chaineDeSport, matchsDuJour, type Diffuse } from '@/domaine/soir';
import { plat } from '@/domaine/titres';
import { indexer, useCatalogue } from './catalogue';
import { useGuide, useGuideDe, useMaintenant } from './guide';
import { usePreferences } from './preferences';

/** Le guide se demande chaîne par chaîne : on se limite à celles qui comptent. */
const COMBIEN = { accueil: { chaines: 16, sport: 10 }, page: { chaines: 40, sport: 40 } };

const sports = new WeakMap<Catalogue, Chaine[]>();
function chainesDeSport(c: Catalogue): Chaine[] {
  let l = sports.get(c);
  if (!l) {
    const { categories } = indexer(c);
    sports.set(c, (l = c.chaines.filter((x) => x.epg && chaineDeSport(x, x.categories.map((k) => categories.get(k)?.nom ?? '')))));
  }
  return l;
}

export function useSoir(ou: 'accueil' | 'page'): { soiree: Diffuse<Chaine>[]; matchs: Diffuse<Chaine>[] } {
  const catalogue = useCatalogue();
  const favorites = usePreferences((e) => e.chainesFavorites);
  const guide = useGuide();
  const maintenant = useMaintenant();
  const { chaines, sport, toutes } = useMemo(() => {
    const { chaines: index } = indexer(catalogue);
    const siennes = favorites.flatMap((id) => index.get(id) ?? []);
    const toutSport = chainesDeSport(catalogue);
    const chaines = [...new Set([...siennes, ...catalogue.chaines.filter((c) => c.epg && c.logo).slice(0, COMBIEN[ou].chaines)])].slice(0, Math.max(siennes.length, COMBIEN[ou].chaines));
    const sport = new Set(toutSport);
    return { chaines, sport, toutes: [...new Set([...chaines, ...toutSport.slice(0, COMBIEN[ou].sport)])] };
  }, [catalogue, favorites, ou]);
  useGuideDe(toutes, `soir ${ou}`);
  return useMemo(() => ({ soiree: ceSoir(chaines, guide, maintenant), matchs: matchsDuJour(toutes, guide, (c) => sport.has(c), maintenant) }), [chaines, toutes, sport, guide, maintenant]);
}

const images = new WeakMap<Catalogue, Map<string, string>>();
/** Un film du catalogue qui passe aussi à la télé prête son affiche. */
export function imageDe(catalogue: Catalogue, titre: string): string | undefined {
  let m = images.get(catalogue);
  if (!m) {
    m = new Map();
    for (const x of [...catalogue.films, ...catalogue.series]) if (x.affiche && !m.has(x.cle)) m.set(x.cle, x.affiche);
    images.set(catalogue, m);
  }
  return m.get(plat(titre));
}
