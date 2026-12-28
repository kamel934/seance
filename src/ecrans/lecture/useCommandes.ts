import { useCallback, useEffect, useState } from 'react';

const DELAI = 4_000;

/** Les commandes s’effacent quand on n’y touche plus, sauf si quelque chose les retient. */
export function useCommandes(retenues: boolean) {
  const [visibles, setVisibles] = useState(true);
  const [touche, setTouche] = useState(0);
  useEffect(() => {
    if (!visibles || retenues) return;
    const minuterie = setTimeout(() => setVisibles(false), DELAI);
    return () => clearTimeout(minuterie);
  }, [visibles, retenues, touche]);

  /** On vient de s’en servir : elles restent encore un peu. */
  const toucher = useCallback(() => {
    setVisibles(true);
    setTouche((n) => n + 1);
  }, []);
  const basculer = useCallback(() => setVisibles((v) => !v), []);
  return { visibles: visibles || retenues, toucher, basculer };
}
